(* Moves of more values than there are registers, at a self tail call and
   at a jump: twenty ints, strings, words of 64 bits and reals, each of
   which is in a register or in a slot of the frame, or beside it, before
   the move and after it. turn moves them round in cycles of one, two,
   three, five and nine, spread gives one value to several places and
   gives others up, and shift moves every one five places on; the numbers
   are added to on the way where a place's value is also its own. mixed has
   ten of each at once in a loop that allocates, over a small heap that is
   checked (the .vmargs), to and fro says between two loops that jump to
   each other, and wide returns fourteen values where a function that is
   not known may return to its callers. *)
fun number s = valOf (Int.fromString s)
fun say (what, xs) = print (what ^ ": " ^ String.concatWith " " xs ^ "\n")

fun turn_i (n : int, i0 : int, i1, i2, i3, i4, i5, i6, i7, i8, i9, i10,
        i11, i12, i13, i14, i15, i16, i17, i18, i19) =
  if n = 0 then [i0, i1, i2, i3, i4, i5, i6, i7, i8, i9,
                 i10, i11, i12, i13, i14, i15, i16, i17, i18, i19]
  else turn_i (n - 1, i0 + n, i2, i1, i4, i5,
          i3, i7, i8, i9, i10,
          i6, i12, i13, i14, i15,
          i16, i17, i18, i19, i11)
fun turn_s (n : int, s0 : string, s1, s2, s3, s4, s5, s6, s7, s8, s9, s10,
        s11, s12, s13, s14, s15, s16, s17, s18, s19) =
  if n = 0 then [s0, s1, s2, s3, s4, s5, s6, s7, s8, s9,
                 s10, s11, s12, s13, s14, s15, s16, s17, s18, s19]
  else turn_s (n - 1, s0, s2, s1, s4, s5,
          s3, s7, s8, s9, s10,
          s6, s12, s13, s14, s15,
          s16, s17, s18, s19, s11)
fun turn_w (n : int, w0 : Word64.word, w1, w2, w3, w4, w5, w6, w7, w8, w9, w10,
        w11, w12, w13, w14, w15, w16, w17, w18, w19) =
  if n = 0 then [w0, w1, w2, w3, w4, w5, w6, w7, w8, w9,
                 w10, w11, w12, w13, w14, w15, w16, w17, w18, w19]
  else turn_w (n - 1, Word64.+ (w0, 0w3), w2, w1, w4, w5,
          w3, w7, w8, w9, w10,
          w6, w12, w13, w14, w15,
          w16, w17, w18, w19, w11)
fun turn_r (n : int, r0 : real, r1, r2, r3, r4, r5, r6, r7, r8, r9, r10,
        r11, r12, r13, r14, r15, r16, r17, r18, r19) =
  if n = 0 then [r0, r1, r2, r3, r4, r5, r6, r7, r8, r9,
                 r10, r11, r12, r13, r14, r15, r16, r17, r18, r19]
  else turn_r (n - 1, r0 + 2.0, r2, r1, r4, r5,
          r3, r7, r8, r9, r10,
          r6, r12, r13, r14, r15,
          r16, r17, r18, r19, r11)
fun spread_i (n : int, i0 : int, i1, i2, i3, i4, i5, i6, i7, i8, i9, i10,
        i11, i12, i13, i14, i15, i16, i17, i18, i19) =
  if n = 0 then [i0, i1, i2, i3, i4, i5, i6, i7, i8, i9,
                 i10, i11, i12, i13, i14, i15, i16, i17, i18, i19]
  else spread_i (n - 1, i1, i2, i3, i4, i0,
          i6, i5, i7 + n, i5, i5,
          i0, i10, i11, i3, i15,
          i14, i16 + n, i16, i19, i18)
fun spread_s (n : int, s0 : string, s1, s2, s3, s4, s5, s6, s7, s8, s9, s10,
        s11, s12, s13, s14, s15, s16, s17, s18, s19) =
  if n = 0 then [s0, s1, s2, s3, s4, s5, s6, s7, s8, s9,
                 s10, s11, s12, s13, s14, s15, s16, s17, s18, s19]
  else spread_s (n - 1, s1, s2, s3, s4, s0,
          s6, s5, s7, s5, s5,
          s0, s10, s11, s3, s15,
          s14, s16, s16, s19, s18)
fun spread_w (n : int, w0 : Word64.word, w1, w2, w3, w4, w5, w6, w7, w8, w9, w10,
        w11, w12, w13, w14, w15, w16, w17, w18, w19) =
  if n = 0 then [w0, w1, w2, w3, w4, w5, w6, w7, w8, w9,
                 w10, w11, w12, w13, w14, w15, w16, w17, w18, w19]
  else spread_w (n - 1, w1, w2, w3, w4, w0,
          w6, w5, Word64.+ (w7, 0w3), w5, w5,
          w0, w10, w11, w3, w15,
          w14, Word64.+ (w16, 0w3), w16, w19, w18)
fun spread_r (n : int, r0 : real, r1, r2, r3, r4, r5, r6, r7, r8, r9, r10,
        r11, r12, r13, r14, r15, r16, r17, r18, r19) =
  if n = 0 then [r0, r1, r2, r3, r4, r5, r6, r7, r8, r9,
                 r10, r11, r12, r13, r14, r15, r16, r17, r18, r19]
  else spread_r (n - 1, r1, r2, r3, r4, r0,
          r6, r5, r7 + 2.0, r5, r5,
          r0, r10, r11, r3, r15,
          r14, r16 + 2.0, r16, r19, r18)
fun shift_i (n : int, i0 : int, i1, i2, i3, i4, i5, i6, i7, i8, i9, i10,
        i11, i12, i13, i14, i15, i16, i17, i18, i19) =
  if n = 0 then [i0, i1, i2, i3, i4, i5, i6, i7, i8, i9,
                 i10, i11, i12, i13, i14, i15, i16, i17, i18, i19]
  else shift_i (n - 1, i5, i6, i7, i8, i9,
          i10, i11, i12, i13, i14,
          i15, i16, i17, i18, i19,
          i0, i1, i2, i3, i4)
fun shift_s (n : int, s0 : string, s1, s2, s3, s4, s5, s6, s7, s8, s9, s10,
        s11, s12, s13, s14, s15, s16, s17, s18, s19) =
  if n = 0 then [s0, s1, s2, s3, s4, s5, s6, s7, s8, s9,
                 s10, s11, s12, s13, s14, s15, s16, s17, s18, s19]
  else shift_s (n - 1, s5, s6, s7, s8, s9,
          s10, s11, s12, s13, s14,
          s15, s16, s17, s18, s19,
          s0, s1, s2, s3, s4)
fun shift_w (n : int, w0 : Word64.word, w1, w2, w3, w4, w5, w6, w7, w8, w9, w10,
        w11, w12, w13, w14, w15, w16, w17, w18, w19) =
  if n = 0 then [w0, w1, w2, w3, w4, w5, w6, w7, w8, w9,
                 w10, w11, w12, w13, w14, w15, w16, w17, w18, w19]
  else shift_w (n - 1, w5, w6, w7, w8, w9,
          w10, w11, w12, w13, w14,
          w15, w16, w17, w18, w19,
          w0, w1, w2, w3, w4)
fun shift_r (n : int, r0 : real, r1, r2, r3, r4, r5, r6, r7, r8, r9, r10,
        r11, r12, r13, r14, r15, r16, r17, r18, r19) =
  if n = 0 then [r0, r1, r2, r3, r4, r5, r6, r7, r8, r9,
                 r10, r11, r12, r13, r14, r15, r16, r17, r18, r19]
  else shift_r (n - 1, r5, r6, r7, r8, r9,
          r10, r11, r12, r13, r14,
          r15, r16, r17, r18, r19,
          r0, r1, r2, r3, r4)
fun mixed (n : int, i0 : int, i1, i2, i3, i4, i5, i6, i7, i8, i9,
        s0 : string list, s1, s2, s3, s4, s5, s6, s7, s8, s9,
        w0 : Word64.word, w1, w2, w3, w4, w5, w6, w7, w8, w9,
        r0 : real, r1, r2, r3, r4, r5, r6, r7, r8, r9) =
  if n = 0 then
    say ("mixed",
      [Int.toString i0, Int.toString i1, Int.toString i2, Int.toString i3, Int.toString i4,
       Int.toString i5, Int.toString i6, Int.toString i7, Int.toString i8, Int.toString i9,
       String.concat s0, String.concat s1, String.concat s2, String.concat s3, String.concat s4,
       String.concat s5, String.concat s6, String.concat s7, String.concat s8, String.concat s9,
       Word64.toString w0, Word64.toString w1, Word64.toString w2, Word64.toString w3,
       Word64.toString w4, Word64.toString w5, Word64.toString w6, Word64.toString w7,
       Word64.toString w8, Word64.toString w9,
       Int.toString (Real.round r0), Int.toString (Real.round r1), Int.toString (Real.round r2),
       Int.toString (Real.round r3), Int.toString (Real.round r4), Int.toString (Real.round r5),
       Int.toString (Real.round r6), Int.toString (Real.round r7), Int.toString (Real.round r8), Int.toString (Real.round r9)])
  else mixed (n - 1, i1, i2, i0, i4, i3 + 1,
          i6, i7, i8, i9, i5,
          s1, s2, s0, s4, Int.toString n :: List.take (s3, 2),
          s6, s7, s8, s9, s5,
          w1, w2, w0, w4, Word64.xorb (w3, 0w5),
          w6, w7, w8, w9, w5,
          r1, r2, r0, r4, r3 + 1.0,
          r6, r7, r8, r9, r5)
fun to (n : int, i0 : int, i1, i2, i3, i4, i5, i6, i7, i8, i9,
        s0 : string list, s1, s2, s3, s4, s5, s6, s7, s8, s9,
        w0 : Word64.word, w1, w2, w3, w4, w5, w6, w7, w8, w9,
        r0 : real, r1, r2, r3, r4, r5, r6, r7, r8, r9) =
  if n <= 0 then
    say ("to",
      [Int.toString i0, Int.toString i1, Int.toString i2, Int.toString i3, Int.toString i4,
       Int.toString i5, Int.toString i6, Int.toString i7, Int.toString i8, Int.toString i9,
       String.concat s0, String.concat s1, String.concat s2, String.concat s3, String.concat s4,
       String.concat s5, String.concat s6, String.concat s7, String.concat s8, String.concat s9,
       Word64.toString w0, Word64.toString w1, Word64.toString w2, Word64.toString w3,
       Word64.toString w4, Word64.toString w5, Word64.toString w6, Word64.toString w7,
       Word64.toString w8, Word64.toString w9,
       Int.toString (Real.round r0), Int.toString (Real.round r1), Int.toString (Real.round r2),
       Int.toString (Real.round r3), Int.toString (Real.round r4), Int.toString (Real.round r5),
       Int.toString (Real.round r6), Int.toString (Real.round r7), Int.toString (Real.round r8), Int.toString (Real.round r9)])
  else fro (n - 1, i1, i2, i0, i4, i3 + 1,
          i6, i7, i8, i9, i5,
          s1, s2, s0, s4, Int.toString n :: List.take (s3, 2),
          s6, s7, s8, s9, s5,
          w1, w2, w0, w4, Word64.xorb (w3, 0w5),
          w6, w7, w8, w9, w5,
          r1, r2, r0, r4, r3 + 1.0,
          r6, r7, r8, r9, r5)
and fro (n, i0, i1, i2, i3, i4, i5, i6, i7, i8, i9,
        s0, s1, s2, s3, s4, s5, s6, s7, s8, s9,
        w0, w1, w2, w3, w4, w5, w6, w7, w8, w9,
        r0, r1, r2, r3, r4, r5, r6, r7, r8, r9) =
  if n mod 3 = 0 then fro (n - 1, i2, i0, i1, i4, i3, i9, i5, i6, i7, i8,
          s2, s0, s1, s4, s3, s9, s5, s6, s7, s8,
          w2, w0, w1, w4, w3, w9, w5, w6, w7, w8,
          r2, r0, r1, r4, r3, r9, r5, r6, r7, r8)
  else to (n - 1, i2, i0, i1, i4, i3, i9, i5, i6, i7, i8,
          s2, s0, s1, s4, s3, s9, s5, s6, s7, s8,
          w2, w0, w1, w4, w3, w9, w5, w6, w7, w8,
          r2, r0, r1, r4, r3, r9, r5, r6, r7, r8)
fun wide (f, n : int, t) =
  if n < 0 then f n
  else
    let
      val a0 = n val a1 = n * 2 val a2 = n * 3 val a3 = t ^ "3" val a4 = n * 5 val a5 = n * 6 val a6 = n * 7
      val a7 = t ^ "7" val a8 = n * 9 val a9 = n * 10 val a10 = n * 11 val a11 = t ^ "11" val a12 = n * 13 val a13 = n * 14
    in if n mod 7 = 3 then wide (f, n - 1, t ^ "!") else (a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13) end
fun sum (f, n, t, x, y) =
  if n = ~3 then (x, y)
  else
    let val (a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13) = wide (f, n, t)
    in sum (f, n - 1, t, (x + a0 + 2 * a1 + 3 * a2 + 4 * a4 + 5 * a5 + 6 * a6 + 7 * a8 + 8 * a9 + 9 * a10 + 10 * a12 + 11 * a13) mod 1000003,
            (y + size a3 + 2 * size a7 + 3 * size a11) mod 1000003) end
fun all (n, k, t) =
 (say ("turn_i", List.map Int.toString (turn_i (n, k + 0, k + 1, k + 4, k + 9,
      k + 16, k + 25, k + 36, k + 49,
      k + 64, k + 81, k + 100, k + 121,
      k + 144, k + 169, k + 196, k + 225,
      k + 256, k + 289, k + 324, k + 361)));
 say ("turn_s", List.map (fn s => s) (turn_s (n, "s" ^ Int.toString (k - 1), "s" ^ Int.toString (k + 0), "s" ^ Int.toString (k + 1), "s" ^ Int.toString (k + 2),
      "s" ^ Int.toString (k + 3), "s" ^ Int.toString (k + 4), "s" ^ Int.toString (k + 5), "s" ^ Int.toString (k + 6),
      "s" ^ Int.toString (k + 7), "s" ^ Int.toString (k + 8), "s" ^ Int.toString (k + 9), "s" ^ Int.toString (k + 10),
      "s" ^ Int.toString (k + 11), "s" ^ Int.toString (k + 12), "s" ^ Int.toString (k + 13), "s" ^ Int.toString (k + 14),
      "s" ^ Int.toString (k + 15), "s" ^ Int.toString (k + 16), "s" ^ Int.toString (k + 17), "s" ^ Int.toString (k + 18))));
 say ("turn_w", List.map Word64.toString (turn_w (n, Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 0)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 1)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 2)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 3)),
      Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 4)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 5)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 6)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 7)),
      Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 8)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 9)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 10)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 11)),
      Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 12)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 13)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 14)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 15)),
      Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 16)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 17)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 18)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 19)))));
 say ("turn_r", List.map (Int.toString o Real.round) (turn_r (n, Real.fromInt (k + 0), Real.fromInt (k + 3), Real.fromInt (k + 12), Real.fromInt (k + 27),
      Real.fromInt (k + 48), Real.fromInt (k + 75), Real.fromInt (k + 108), Real.fromInt (k + 147),
      Real.fromInt (k + 192), Real.fromInt (k + 243), Real.fromInt (k + 300), Real.fromInt (k + 363),
      Real.fromInt (k + 432), Real.fromInt (k + 507), Real.fromInt (k + 588), Real.fromInt (k + 675),
      Real.fromInt (k + 768), Real.fromInt (k + 867), Real.fromInt (k + 972), Real.fromInt (k + 1083))));
 say ("spread_i", List.map Int.toString (spread_i (n, k + 0, k + 1, k + 4, k + 9,
      k + 16, k + 25, k + 36, k + 49,
      k + 64, k + 81, k + 100, k + 121,
      k + 144, k + 169, k + 196, k + 225,
      k + 256, k + 289, k + 324, k + 361)));
 say ("spread_s", List.map (fn s => s) (spread_s (n, "s" ^ Int.toString (k - 1), "s" ^ Int.toString (k + 0), "s" ^ Int.toString (k + 1), "s" ^ Int.toString (k + 2),
      "s" ^ Int.toString (k + 3), "s" ^ Int.toString (k + 4), "s" ^ Int.toString (k + 5), "s" ^ Int.toString (k + 6),
      "s" ^ Int.toString (k + 7), "s" ^ Int.toString (k + 8), "s" ^ Int.toString (k + 9), "s" ^ Int.toString (k + 10),
      "s" ^ Int.toString (k + 11), "s" ^ Int.toString (k + 12), "s" ^ Int.toString (k + 13), "s" ^ Int.toString (k + 14),
      "s" ^ Int.toString (k + 15), "s" ^ Int.toString (k + 16), "s" ^ Int.toString (k + 17), "s" ^ Int.toString (k + 18))));
 say ("spread_w", List.map Word64.toString (spread_w (n, Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 0)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 1)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 2)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 3)),
      Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 4)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 5)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 6)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 7)),
      Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 8)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 9)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 10)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 11)),
      Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 12)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 13)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 14)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 15)),
      Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 16)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 17)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 18)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 19)))));
 say ("spread_r", List.map (Int.toString o Real.round) (spread_r (n, Real.fromInt (k + 0), Real.fromInt (k + 3), Real.fromInt (k + 12), Real.fromInt (k + 27),
      Real.fromInt (k + 48), Real.fromInt (k + 75), Real.fromInt (k + 108), Real.fromInt (k + 147),
      Real.fromInt (k + 192), Real.fromInt (k + 243), Real.fromInt (k + 300), Real.fromInt (k + 363),
      Real.fromInt (k + 432), Real.fromInt (k + 507), Real.fromInt (k + 588), Real.fromInt (k + 675),
      Real.fromInt (k + 768), Real.fromInt (k + 867), Real.fromInt (k + 972), Real.fromInt (k + 1083))));
 say ("shift_i", List.map Int.toString (shift_i (n, k + 0, k + 1, k + 4, k + 9,
      k + 16, k + 25, k + 36, k + 49,
      k + 64, k + 81, k + 100, k + 121,
      k + 144, k + 169, k + 196, k + 225,
      k + 256, k + 289, k + 324, k + 361)));
 say ("shift_s", List.map (fn s => s) (shift_s (n, "s" ^ Int.toString (k - 1), "s" ^ Int.toString (k + 0), "s" ^ Int.toString (k + 1), "s" ^ Int.toString (k + 2),
      "s" ^ Int.toString (k + 3), "s" ^ Int.toString (k + 4), "s" ^ Int.toString (k + 5), "s" ^ Int.toString (k + 6),
      "s" ^ Int.toString (k + 7), "s" ^ Int.toString (k + 8), "s" ^ Int.toString (k + 9), "s" ^ Int.toString (k + 10),
      "s" ^ Int.toString (k + 11), "s" ^ Int.toString (k + 12), "s" ^ Int.toString (k + 13), "s" ^ Int.toString (k + 14),
      "s" ^ Int.toString (k + 15), "s" ^ Int.toString (k + 16), "s" ^ Int.toString (k + 17), "s" ^ Int.toString (k + 18))));
 say ("shift_w", List.map Word64.toString (shift_w (n, Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 0)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 1)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 2)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 3)),
      Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 4)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 5)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 6)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 7)),
      Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 8)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 9)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 10)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 11)),
      Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 12)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 13)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 14)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 15)),
      Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 16)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 17)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 18)), Word64.* (0wxF123456789ABCDEF, Word64.fromInt (k + 19)))));
 say ("shift_r", List.map (Int.toString o Real.round) (shift_r (n, Real.fromInt (k + 0), Real.fromInt (k + 3), Real.fromInt (k + 12), Real.fromInt (k + 27),
      Real.fromInt (k + 48), Real.fromInt (k + 75), Real.fromInt (k + 108), Real.fromInt (k + 147),
      Real.fromInt (k + 192), Real.fromInt (k + 243), Real.fromInt (k + 300), Real.fromInt (k + 363),
      Real.fromInt (k + 432), Real.fromInt (k + 507), Real.fromInt (k + 588), Real.fromInt (k + 675),
      Real.fromInt (k + 768), Real.fromInt (k + 867), Real.fromInt (k + 972), Real.fromInt (k + 1083))));
 mixed (n, k + 0, k + 1, k + 2, k + 3, k + 4, k + 5, k + 6, k + 7, k + 8, k + 9,
         [t, "0"], [t, "1"], [t, "2"], [t, "3"], [t, "4"], [t, "5"], [t, "6"], [t, "7"], [t, "8"], [t, "9"],
         Word64.fromInt (k + 0), Word64.fromInt (k + 7), Word64.fromInt (k + 14), Word64.fromInt (k + 21), Word64.fromInt (k + 28),
         Word64.fromInt (k + 35), Word64.fromInt (k + 42), Word64.fromInt (k + 49), Word64.fromInt (k + 56), Word64.fromInt (k + 63),
         Real.fromInt (k + 0), Real.fromInt (k + 9), Real.fromInt (k + 18), Real.fromInt (k + 27), Real.fromInt (k + 36),
         Real.fromInt (k + 45), Real.fromInt (k + 54), Real.fromInt (k + 63), Real.fromInt (k + 72), Real.fromInt (k + 81));
 to (n, k + 0, k + 1, k + 2, k + 3, k + 4, k + 5, k + 6, k + 7, k + 8, k + 9,
         [t, "0"], [t, "1"], [t, "2"], [t, "3"], [t, "4"], [t, "5"], [t, "6"], [t, "7"], [t, "8"], [t, "9"],
         Word64.fromInt (k + 0), Word64.fromInt (k + 7), Word64.fromInt (k + 14), Word64.fromInt (k + 21), Word64.fromInt (k + 28),
         Word64.fromInt (k + 35), Word64.fromInt (k + 42), Word64.fromInt (k + 49), Word64.fromInt (k + 56), Word64.fromInt (k + 63),
         Real.fromInt (k + 0), Real.fromInt (k + 9), Real.fromInt (k + 18), Real.fromInt (k + 27), Real.fromInt (k + 36),
         Real.fromInt (k + 45), Real.fromInt (k + 54), Real.fromInt (k + 63), Real.fromInt (k + 72), Real.fromInt (k + 81));
 let val (x, y) = sum (fn n => (n, 1, 2, "x", 4, 5, 6, "yy", 8, 9, 10, "zzz", 12, 13), n, t, 0, 0)
  in say ("wide", [Int.toString x, Int.toString y]) end)
val () = all (number "1009", number "1", "t")
