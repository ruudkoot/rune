(* Division by a constant in the native back end: the plan of the JIT's
   (runtime/register/jit/divplan.h) and its steps (ms_div_const, masm.c),
   for an int's div, mod, quot and rem, a word's div and mod, and those of
   Int64.int and Word64.word. A power of two goes by shifts and masks; any
   other divisor by the high half of a product with a magic number and the
   floor's or the truncation's fix-up (Granlund and Montgomery, "Division
   by invariant integers using multiplication", PLDI 1994; Warren, Hacker's
   Delight, 2nd ed., chapter 10). The steps are data: the selection
   (select.sml) makes code of them, and tests/compiler/native-divide.sml
   runs them against IntInf's division.

   0, and ~1 of a signed division, have no steps: the general path raises
   Div for the first and Overflow for the least number divided by the
   second. By any other divisor no quotient is past the dividend's own bits,
   so that nothing is left to raise. *)
structure NativeDivide =
struct
  datatype operation = Div | Mod | Quot | Rem

  (* N the dividend's 64 bits, and at the end the result's; the others clobbered *)
  datatype reg = N | X | Y | Z
  (* Each on 64 bits, which wrap; the register named first is the one written. *)
  datatype step =
      Copy of reg * reg
    | Set of reg * IntInf.int              (* its bits those of the number, from ~2^63 to 2^64 - 1 *)
    | Add of reg * reg
    | Sub of reg * reg
    | Xor of reg * reg
    | Neg of reg
    | Shl of reg * int                     (* by 1 to 63, as the next two *)
    | Shr of reg * int
    | Sar of reg * int
    | And of reg * IntInf.int              (* clobbers Y, which is not the register *)
    | Times of reg * reg * IntInf.int      (* the second by the number; clobbers Y, which is neither *)
    | High of bool                         (* N the high half of N times X, signed (true) or not; clobbers Y *)

  val two63 : IntInf.int = IntInf.pow (2, 63)
  val two64 : IntInf.int = IntInf.pow (2, 64)

  (* Of 0 <= n < 2^bits (bits 63 or 64) and a divisor d, 3 or more and no
     power of two: m and s with n div d = m n div 2^(64 + s). m is
     2^(bits + l) div d + 1 for the least l for which that is within
     2^l of the quotient's multiple (Granlund and Montgomery, theorem 4.2),
     which it is at d's own bits at the latest: below 2^64 for 63 bits, and
     below 2^65 for 64. *)
  fun unsignedMagic (d, bits) =
    let
      val most = IntInf.log2 (IntInf.- (d, 1)) + 1
      fun go l =
        let val (q, r) = IntInf.divMod (IntInf.pow (2, bits + l), d)
        in if l < most andalso IntInf.> (IntInf.- (d, r), IntInf.pow (2, l)) then go (l + 1)
           else (IntInf.+ (q, 1), bits + l - 64) end
    in go (64 - bits) end

  (* Of a signed n of 64 bits and a divisor of size d, 3 or more and no
     power of two: m and s with the quotient's size m |n| div 2^(64 + s)
     (Hacker's Delight, figure 10-1); m is below 2^64. *)
  fun signedMagic (d, negative) =
    let
      val t = if negative then IntInf.+ (two63, 1) else two63
      val nc = IntInf.- (IntInf.- (t, 1), IntInf.mod (t, d))
      fun go p =
        let val (q, r) = IntInf.divMod (IntInf.pow (2, p), d) val left = IntInf.- (d, r)
        in if IntInf.> (IntInf.pow (2, p), IntInf.* (nc, left)) then (IntInf.+ (q, 1), p - 64) else go (p + 1) end
    in go 64 end

  fun shift (_, _, 0) = []
    | shift (how, r, k) = [how (r, k)]

  (* The steps of an operation by the divisor, on a dividend that is signed,
     of 64 bits or fewer, or not, and below 2^bits (bits 63 or 64); a word's
     operations are Div and Mod. *)
  fun steps {oper, signed, bits, divisor = c : IntInf.int} : step list option =
    let
      val negative = IntInf.< (c, 0)
      val size = IntInf.abs c
      val floor = case oper of Div => true | Mod => true | _ => false
      val quotient = case oper of Div => true | Quot => true | _ => false
      (* N the truncation's quotient and X its remainder: the result. Where
         c < 0 and the remainder is above 0, the floor's quotient is one less
         and its remainder c more: Z is then ~1, else 0. *)
      val fix =
        if not floor then (if quotient then [] else [Copy (N, X)])
        else
          [Copy (Z, X), Neg Z, Sar (Z, 63)]
          @ (if quotient then [Add (N, Z)] else [And (Z, c), Add (X, Z), Copy (N, X)])
    in
      if c = 0 orelse (signed andalso c = ~1) orelse (not signed andalso negative) then NONE
      else if c = 1 then SOME (if quotient then [] else [Set (N, 0)])
      else if IntInf.andb (size, IntInf.- (size, 1)) = 0 then
        let val k = IntInf.log2 size
        in
          SOME (if not signed orelse (floor andalso not negative) then
                  (* the floor by 2^k, of a negative number too *)
                  if quotient then [if signed then Sar (N, k) else Shr (N, k)] else [And (N, IntInf.- (size, 1))]
                else
                  (* 2^k - 1 more where n < 0, then the shift *)
                  [Copy (X, N), Sar (N, 63), Shr (N, 64 - k), Add (N, X), Sar (N, k)]
                  @ (if oper = Quot then [] else [Copy (Y, N), Shl (Y, k), Sub (X, Y)])
                  @ (if negative then [Neg N] else [])
                  @ fix)
        end
      else if not signed then
        let
          val (m, s) = unsignedMagic (c, bits)
        in
          SOME ([Copy (X, N)]
                @ (if IntInf.< (m, two64) then [Set (N, m), High false] @ shift (Shr, N, s)
                   (* by the 65 bits of m: t the high half of the lower 64
                      times n, and t + (n - t) div 2, which fits in 64 *)
                   else [Set (N, IntInf.- (m, two64)), High false, Copy (Z, X), Sub (Z, N), Shr (Z, 1), Add (N, Z)]
                        @ shift (Shr, N, s - 1))
                @ (if quotient then [] else [Times (N, N, c), Sub (X, N), Copy (N, X)]))
        end
      else if floor andalso not negative then
        (* with Z the sign's mask, 0 or ~1: n xor Z is not negative, and
           below 2^63, and the quotient is Z xor (n xor Z) div c *)
        let val (m, s) = unsignedMagic (c, 63)
        in
          SOME ([Copy (Z, N), Sar (Z, 63), Copy (X, N), Xor (X, Z), Set (N, m), High false] @ shift (Shr, N, s)
                @ (if quotient then [Xor (N, Z)]
                   else [Times (N, N, c), Sub (X, N), Xor (X, Z), And (Z, c), Add (X, Z), Copy (N, X)]))
        end
      else
        let
          val (m, s) = signedMagic (size, negative)
          (* the multiplier has c's sign; past 63 bits its own is the other
             one's, and n makes that good *)
          val wide = IntInf.>= (m, two63) andalso not (negative andalso m = two63)
        in
          SOME ([Copy (X, N), Set (N, if negative then IntInf.- (if wide then two64 else 0, m) else m), High true]
                @ (if wide then [if negative then Sub (N, X) else Add (N, X)] else [])
                @ shift (Sar, N, s)
                @ [Copy (Y, N), Shr (Y, 63), Add (N, Y)]      (* one more where it is negative *)
                @ (if oper = Quot then [] else [Times (Z, N, c), Sub (X, Z)] @ fix))
        end
    end
end
