(* The native back end's division by a constant (lib/native/backend/
   divide.sml): the steps of each operation by each of a hundred and a half
   divisors -- the cases of tests/register/divconst_test.c: every size, both
   signs, the edges, the primes of Pickle.hash -- run here on 64 bits, as the
   machines run them, on dividends of every size, the edges and the multiples
   of the divisor around each, against IntInf's division. A signed operation
   is of every dividend of 64 bits (an int of 63 is one), an unsigned one of
   those below 2^63 (a word's) or of all (a Word64.word's). *)
structure NativeDivideTests =
struct
  structure D = NativeDivide
  type number = IntInf.int
  val two63 : number = IntInf.pow (2, 63)
  val two64 : number = IntInf.pow (2, 64)
  (* 64 bits as a number from 0, and those read with their sign *)
  fun low (n : number) = IntInf.mod (n, two64)
  fun signed (n : number) = if n >= two63 then n - two64 else n

  (* what the steps leave in N; the registers begin with bits that no step may rely on *)
  fun run (steps, n) =
    let
      val junk : number = 0x5A5A5A5A5A5A5A5A
      val regs = (ref n, ref junk, ref junk, ref junk)
      fun at D.N = #1 regs | at D.X = #2 regs | at D.Y = #3 regs | at D.Z = #4 regs
      fun set (r, k) = at r := low k
      fun get r = !(at r)
      fun by k = Word.fromInt k
      (* a step gives Y up where the machines may *)
      fun lose () = set (D.Y, junk)
      fun count k = if k < 1 orelse k > 63 then raise Fail "a shift past 63" else ()
      fun one step =
        case step of
          D.Copy (d, r) => set (d, get r)
        | D.Set (d, k) => if k < ~two63 orelse k >= two64 then raise Fail "a number past 64 bits" else set (d, k)
        | D.Add (d, r) => set (d, get d + get r)
        | D.Sub (d, r) => set (d, get d - get r)
        | D.Xor (d, r) => set (d, IntInf.xorb (get d, get r))
        | D.Neg d => set (d, ~ (get d))
        | D.Shl (d, k) => (count k; set (d, IntInf.<< (get d, by k)))
        | D.Shr (d, k) => (count k; set (d, IntInf.~>> (get d, by k)))
        | D.Sar (d, k) => (count k; set (d, IntInf.~>> (signed (get d), by k)))
        | D.And (d, k) => (lose (); set (d, IntInf.andb (get d, low k)))
        | D.Times (d, r, k) => (lose (); set (d, get r * low k))
        | D.High sg =>
            let fun v r = if sg then signed (get r) else get r
                val product = v D.N * v D.X
            in lose (); set (D.N, IntInf.~>> (product, 0w64)) end
    in List.app one steps; get D.N end

  (* the definition *)
  fun wanted (oper, n : number, c : number) =
    case oper of D.Div => n div c | D.Mod => n mod c | D.Quot => IntInf.quot (n, c) | D.Rem => IntInf.rem (n, c)

  val seed = ref (0wx9E3779B97F4A7C15 : Word64.word)
  fun next () =
    let
      val x = !seed
      val x = Word64.xorb (x, Word64.<< (x, 0w13))
      val x = Word64.xorb (x, Word64.>> (x, 0w7))
      val x = Word64.xorb (x, Word64.<< (x, 0w17))
    in seed := x; x end
  fun random () : number = Word64.toLargeInt (next ())
  (* a number of a random size, its bits 1 to 64 *)
  fun sized () =
    let val top : number = IntInf.pow (2, Word64.toInt (Word64.andb (next (), 0w63))) in top + random () mod top end
  fun either (n : number) = if random () mod 2 = 0 then n else ~ n

  (* the ways a divisor is divided by *)
  val ways = [{signed = true, bits = 64, opers = [D.Div, D.Mod, D.Quot, D.Rem]},
              {signed = false, bits = 63, opers = [D.Div, D.Mod]}, {signed = false, bits = 64, opers = [D.Div, D.Mod]}]
  fun name oper = case oper of D.Div => "div" | D.Mod => "mod" | D.Quot => "quot" | D.Rem => "rem"
  val edges : number list =
    [0, 1, 2, 3, ~1, ~2, two63, two63 + 1, two63 - 1, two63 - 2, two63 div 2, two63 div 2 - 1, ~ (two63 div 2), 0x100000000]
  fun around (n : number) = List.map (fn e => n + e) [~2, ~1, 0, 1, 2]
  (* by the 64 bits of c, read as each way reads them *)
  fun test say (c : number) =
    let
      val near = List.concat (List.tabulate (13, fn k => around (c * IntInf.fromInt k) @ around (~ (c * IntInf.fromInt k))))
      val size : number = if c = 0 then 1 else IntInf.abs c
      val ends = List.concat (List.map (fn most => around (IntInf.quot (most, size) * size)) [two64 - 1, two63 - 1, ~two63, two63 div 2 - 1])
      val dividends = List.map low (edges @ near @ ends @ List.tabulate (30, fn _ => either (sized ())))
      fun way {signed = sg, bits, opers} =
        List.app (fn oper =>
          let
            val divisor = if sg then signed (low c) else low c
          in
            case D.steps {oper = oper, signed = sg, bits = bits, divisor = divisor} of
              NONE => if divisor = 0 orelse sg andalso divisor = ~1 then ()
                      else say (false, name oper ^ " by " ^ IntInf.toString divisor ^ " has no steps")
            | SOME steps =>
                List.app (fn n =>
                  let
                    val n = if bits = 63 then n mod two63 else n
                    val got = run (steps, n) val want = low (wanted (oper, if sg then signed n else n, divisor))
                  in
                    if got = want then ()
                    else say (false, (if sg then "signed " else "unsigned ") ^ IntInf.toString n ^ " " ^ name oper ^ " " ^ IntInf.toString divisor
                                     ^ " of " ^ Int.toString bits ^ " bits gives " ^ IntInf.toString got ^ ", not " ^ IntInf.toString want)
                  end) dividends
          end) opers
    in
      (* (an unsigned way has c where its bits hold it) *)
      List.app (fn w => if #signed w orelse low c < IntInf.pow (2, #bits w) then way w else ()) ways
    end

  val fixed : number list =
    [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 25, 31, 100, 641, 1000, 65536, 65537, 1000003,
     16777213, 16777199, 16777183, 16777153, 16777216,              (* Pickle.hash's primes *)
     2147483647, 2147483648, 2147483649, 4294967291, 4294967295, 4294967296,
     0x1FFFFFFFFFFFFFFF, 0x2000000000000000, 0x2000000000000001, 0x3FFFFFFFFFFFFFFF, 0x4000000000000000, 0x4000000000000001,
     4611686018427387847, 3074457345618258602, 1537228672809129301, 0x5555555555555555, 0xAAAAAAAAAAAAAAAB,
     0x7FFFFFFFFFFFFFFF, 0x8000000000000000, 0x8000000000000001, 0xFFFFFFFFFFFFFFFE, 0xFFFFFFFFFFFFFFFF]

  fun all say =
    let
      val failures = ref 0
      fun failed (_, what) = (failures := !failures + 1; if !failures > 20 then () else say (false, what))
      fun none (what, r) = say (not (isSome (D.steps r)), "no steps for " ^ what)
    in
      List.app (fn c => (test failed c; test failed (~ c))) fixed;
      List.app (fn () => test failed (either (sized ()))) (List.tabulate (40, fn _ => ()));
      say (!failures = 0, "the steps of a division by a constant give what IntInf's division gives");
      none ("a division by 0", {oper = D.Div, signed = true, bits = 63, divisor = 0});
      none ("a word's by 0", {oper = D.Mod, signed = false, bits = 63, divisor = 0});
      none ("a signed one by ~1", {oper = D.Quot, signed = true, bits = 64, divisor = ~1});
      (* Pickle.hash's: one product, of a multiplier of 64 bits *)
      say (List.length (List.filter (fn D.High _ => true | _ => false)
                                    (valOf (D.steps {oper = D.Mod, signed = true, bits = 63, divisor = 16777213}))) = 1,
           "x mod 16777213 takes one high half of a product")
    end
end
