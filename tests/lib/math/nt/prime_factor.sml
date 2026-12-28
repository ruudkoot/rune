(* libraries: test/unit rational random math/algebra math/nt *)
(* M7 black-box acceptance tests for lib/math/nt: Prime and FactorInt. *)

structure PrimeFactorTest =
struct
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun zs (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => Expect.fail ("bad IntInf literal: " ^ s)

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun zpow2 (e : int) : IntInf.int = IntInf.<< (z 1, Word.fromInt e)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intVecShow (v : IntInf.int vector) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString (vecToList v)) ^ "]"

  fun intListShow (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun isAsciiOnly (s : string) : bool =
    let
      val n = String.size s
      fun go i =
        if i >= n then true
        else Char.ord (String.sub (s, i)) < 128 andalso go (i + 1)
    in
      go 0
    end

  fun containsSub (haystack : string, needle : string) : bool =
    let
      val nh = String.size haystack
      val nn = String.size needle
      fun matchAt i j =
        if j >= nn then true
        else String.sub (haystack, i + j) = String.sub (needle, j) andalso matchAt i (j + 1)
      fun scan i =
        if i + nn > nh then false
        else if matchAt i 0 then true
        else scan (i + 1)
    in
      nn = 0 orelse scan 0
    end

  fun isCanonicalPairs (pairs : (IntInf.int * int) list) : bool =
    let
      fun go prev [] = true
        | go prev ((p, e) :: rest) =
            e >= 1
            andalso (case prev of NONE => true | SOME p0 => IntInf.< (p0, p))
            andalso go (SOME p) rest
    in
      go NONE pairs
    end

  fun checkCompleteFactorization (label : string, n : IntInf.int, mkF : unit -> FactorInt.factorization, requireProven : bool) : unit =
    let
      val f = mkF ()
      val expectedSign =
        if n = z 0 then 0 else if IntInf.< (n, z 0) then ~1 else 1
      val allPrime = List.all (fn (p, _) => Prime.isPrime p) (#factors f)
    in
      Expect.eq Int.toString (label ^ "-sign", expectedSign, fn () => #sign f);
      Expect.that (label ^ "-canonical", isCanonicalPairs (#factors f));
      Expect.that (label ^ "-all-prime", allPrime);
      Expect.eq IntInf.toString (label ^ "-factorBack", n, fn () => FactorInt.factorBack f);
      if requireProven then
        Expect.that (label ^ "-proven", #provenance f = MathError.Proven)
      else ()
    end
    handle MathError.Error e => Expect.fail (label ^ " raised " ^ MathError.format e)

  (* ---- 1. Prime: primality testing and prime powers ---- *)
  fun testPrimeTesting () =
    let
      val nonPrimes = [z ~17, z ~2, z ~1, z 0, z 1]
      val smallPrimes = [z 2, z 3, z 5, z 7, z 11, z 13, z 17, z 37, z 97, z 257, z 65537]
      val smallComposites = [z 4, z 6, z 9, z 15, z 21, z 25, z 49, z 121, z 169, z 221]

      (* Carmichael numbers and strong Miller-Rabin pseudoprimes *)
      val carmichaelAndStrongMr = [
        z 561,
        z 1105,
        z 1729,
        z 2465,
        z 2821,
        z 6601,
        z 8911,
        z 41041,
        z 2047,
        z 1373653,
        z 25326001,
        zs "3215031751",
        zs "2152302898747",
        zs "3474749660383",
        zs "341550071728321",
        zs "3825123056546413051",
        zs "318665857834031151167461"
      ]

      (* Strong Lucas pseudoprimes, Selfridge / Baillie-Wagstaff / Wieferich squares *)
      val lucasAndPswCandidates = [
        z 323,
        z 377,
        z 1159,
        z 1891,
        z 3277,
        z 3827,
        z 4181,
        z 5459,
        z 5777,
        z 10877,
        z 6721,
        zs "1194649",
        zs "12327121"
      ]

      val p64a = zs "2305843009213693951"             (* 2^61 - 1 *)
      val p64b = zs "18446744073709551557"            (* 2^64 - 59 *)
      val p65  = zs "18446744073709551629"            (* 2^64 + 13 *)
      val p127 = zs "170141183460469231731687303715884105727" (* 2^127 - 1 *)
      val p128 = zs "340282366920938463463374607431768211507" (* nextprime(2^128) *)
      val p200 = zs "1606938044258990275541962092341162602522202993782792835301611" (* nextprime(2^200) *)
      val p220 = zs "1684996666696914987166688442938726917102321526408785780068975640793" (* nextprime(2^220) *)

      val comp128a = IntInf.* (p64b, p65)
      val comp128b = IntInf.+ (p127, z 2)
      val comp200a = IntInf.* (p65, p128)
      val comp200b = IntInf.+ (p200, z 2)
      val comp220  = IntInf.* (p127, zs "100000000000000000000000000039")
    in
      List.app
        (fn n =>
          (Expect.that ("isPseudoPrime-nonpos-" ^ IntInf.toString n, not (Prime.isPseudoPrime n));
           Expect.that ("isPrime-nonpos-" ^ IntInf.toString n, not (Prime.isPrime n))))
        nonPrimes;

      List.app
        (fn p =>
          (Expect.that ("isPseudoPrime-small-" ^ IntInf.toString p, Prime.isPseudoPrime p);
           Expect.that ("isPrime-small-" ^ IntInf.toString p, Prime.isPrime p)))
        smallPrimes;

      List.app
        (fn c =>
          (Expect.that ("isPseudoPrime-comp-" ^ IntInf.toString c, not (Prime.isPseudoPrime c));
           Expect.that ("isPrime-comp-" ^ IntInf.toString c, not (Prime.isPrime c))))
        smallComposites;

      List.app
        (fn c =>
          (Expect.that ("isPseudoPrime-carmichael-mr-" ^ IntInf.toString c, not (Prime.isPseudoPrime c));
           Expect.that ("isPrime-carmichael-mr-" ^ IntInf.toString c, not (Prime.isPrime c))))
        carmichaelAndStrongMr;

      List.app
        (fn c =>
          (Expect.that ("isPseudoPrime-lucas-psw-" ^ IntInf.toString c, not (Prime.isPseudoPrime c));
           Expect.that ("isPrime-lucas-psw-" ^ IntInf.toString c, not (Prime.isPrime c))))
        lucasAndPswCandidates;

      List.app
        (fn (tag, p) =>
          (Expect.that ("isPseudoPrime-" ^ tag, Prime.isPseudoPrime p);
           Expect.that ("isPrime-" ^ tag, Prime.isPrime p)))
        [("p64a", p64a), ("p64b", p64b), ("p65", p65),
         ("p127", p127), ("p128", p128), ("p200", p200), ("p220", p220)];

      List.app
        (fn (tag, c) =>
          (Expect.that ("isPseudoPrime-" ^ tag, not (Prime.isPseudoPrime c));
           Expect.that ("isPrime-" ^ tag, not (Prime.isPrime c))))
        [("comp128a", comp128a), ("comp128b", comp128b),
         ("comp200a", comp200a), ("comp200b", comp200b), ("comp220", comp220)];

      (* isPseudoPrimePower & isPrimePower *)
      List.app
        (fn n =>
          (Expect.that ("isPseudoPrimePower-NONE-" ^ IntInf.toString n,
             Prime.isPseudoPrimePower n = NONE);
           Expect.that ("isPrimePower-NONE-" ^ IntInf.toString n,
             Prime.isPrimePower n = NONE)))
        [z ~8, z ~2, z 0, z 1, z 6, z 12, z 15, z 36, z 561,
         zs "341550071728321", comp128a];

      List.app
        (fn (n, expected) =>
          (Expect.that ("isPseudoPrimePower-SOME-" ^ IntInf.toString n,
             Prime.isPseudoPrimePower n = SOME expected);
           Expect.that ("isPrimePower-SOME-" ^ IntInf.toString n,
             Prime.isPrimePower n = SOME expected)))
        [(z 2, (z 2, 1)),
         (z 17, (z 17, 1)),
         (z 4, (z 2, 2)),
         (z 8, (z 2, 3)),
         (z 9, (z 3, 2)),
         (z 27, (z 3, 3)),
         (z 1024, (z 2, 10)),
         (z 2401, (z 7, 4)),
         (zpow2 128, (z 2, 128)),
         (IntInf.pow (z 65537, 3), (z 65537, 3)),
         (p64b, (p64b, 1)),
         (IntInf.* (p64b, p64b), (p64b, 2)),
         (p128, (p128, 1))]
    end

  (* ---- 1b. Prime: modular square roots (Prime.sqrtMod) ---- *)
  fun testPrimeSqrtMod () =
    let
      fun checkRoot (tag, a, p) =
        case Prime.sqrtMod (a, p) of
          NONE => Expect.fail ("sqrtMod-" ^ tag ^ " returned NONE")
        | SOME r =>
            let
              val aNorm = IntInf.mod (a, p)
              val r2 = IntInf.mod (IntInf.* (r, r), p)
            in
              Expect.that ("sqrtMod-" ^ tag ^ "-range",
                IntInf.>= (r, z 0) andalso IntInf.< (r, p));
              Expect.eq IntInf.toString ("sqrtMod-" ^ tag ^ "-sq", aNorm, fn () => r2)
            end
      fun checkNone (tag, a, p) =
        Expect.that ("sqrtMod-" ^ tag ^ "-NONE", Prime.sqrtMod (a, p) = NONE)
      val p3mod4 = zs "2305843009213693951"   (* 2^61 - 1, 3 mod 4 *)
      val p1mod4 = zs "18446744073709551557"  (* 2^64 - 59, 1 mod 4 *)
    in
      (* p = 2 *)
      checkRoot ("p2-0", z 0, z 2);
      checkRoot ("p2-1", z 1, z 2);
      checkRoot ("p2-neg1", z ~1, z 2);
      checkRoot ("p2-4", z 4, z 2);
      checkRoot ("p2-5", z 5, z 2);

      (* a = 0 mod p *)
      checkRoot ("p7-0", z 0, z 7);
      checkRoot ("p7-14", z 14, z 7);
      checkRoot ("p13-neg26", z ~26, z 13);

      (* p = 3 mod 4 *)
      checkRoot ("p3-1", z 1, z 3);
      checkNone ("p3-2", z 2, z 3);
      checkRoot ("p7-2", z 2, z 7);
      checkRoot ("p7-neg5", z ~5, z 7);
      checkNone ("p7-3", z 3, z 7);
      checkRoot ("p23-13", z 13, z 23);
      checkRoot ("p61-sq", IntInf.* (z 1234567, z 1234567), p3mod4);

      (* p = 1 mod 4 (Tonelli-Shanks) *)
      checkRoot ("p5-4", z 4, z 5);
      checkRoot ("p5-neg1", z ~1, z 5);
      checkNone ("p5-2", z 2, z 5);
      checkRoot ("p17-2", z 2, z 17);
      checkNone ("p17-3", z 3, z 17);
      checkRoot ("p41-37", z 37, z 41);
      checkRoot ("p97-35", z 35, z 97);
      checkNone ("p97-5", z 5, z 97);
      checkRoot ("p1000000009-2", z 2, z 1000000009);
      checkRoot ("p64-sq", IntInf.+ (IntInf.* (z 987654321, z 987654321), p1mod4), p1mod4);

      (* Non-prime moduli raise NotPrime *)
      List.app
        (fn badP =>
          expectMathError ("sqrtMod-notPrime-" ^ IntInf.toString badP,
            MathError.NotPrime, fn () => Prime.sqrtMod (z 1, badP)))
        [z ~7, z 0, z 1, z 4, z 6, z 9, z 15, z 561]
    end

  (* ---- 2. Prime: certificates (provePrime, verifyCert, certifiedPrime, exportCert) ---- *)
  fun testPrimeCerts () =
    let
      val primes = [
        ("2", z 2),
        ("17", z 17),
        ("65537", z 65537),
        ("p64", zs "18446744073709551557"),
        ("p128", zs "340282366920938463463374607431768211507"),
        ("p200", zs "1606938044258990275541962092341162602522202993782792835301611"),
        ("p220", zs "1684996666696914987166688442938726917102321526408785780068975640793")
      ]
      val nonPrimes = [
        z ~7, z 0, z 1, z 4, z 15, z 561,
        zs "341550071728321",
        IntInf.* (zs "18446744073709551557", zs "18446744073709551629"),
        IntInf.* (zs "18446744073709551629", zs "340282366920938463463374607431768211507")
      ]
    in
      List.app
        (fn (tag, p) =>
          case Prime.provePrime p of
            NONE => Expect.fail ("provePrime returned NONE for prime " ^ tag)
          | SOME cert =>
              let
                val pariStr = Prime.exportCert (Prime.CertPari, cert)
                val primoStr = Prime.exportCert (Prime.CertPrimo, cert)
                val jsonStr = Prime.exportCert (Prime.CertJson, cert)
                val pStr = IntInf.toString p
              in
                Expect.that ("verifyCert-" ^ tag, Prime.verifyCert cert);
                Expect.eq IntInf.toString ("certifiedPrime-" ^ tag, p, fn () => Prime.certifiedPrime cert);
                Expect.that ("exportCert-pari-" ^ tag,
                  String.size pariStr > 0 andalso isAsciiOnly pariStr andalso containsSub (pariStr, pStr));
                Expect.that ("exportCert-primo-" ^ tag,
                  String.size primoStr > 0 andalso isAsciiOnly primoStr andalso containsSub (primoStr, pStr));
                Expect.that ("exportCert-json-" ^ tag,
                  String.size jsonStr > 0 andalso isAsciiOnly jsonStr
                  andalso containsSub (jsonStr, pStr)
                  andalso containsSub (jsonStr, "{")
                  andalso containsSub (jsonStr, "}"))
              end)
        primes;

      List.app
        (fn c =>
          Expect.that ("provePrime-NONE-" ^ IntInf.toString c,
            case Prime.provePrime c of NONE => true | SOME _ => false))
        nonPrimes
    end

  (* ---- 3. Prime: enumeration, primePi, randomPrime, isRegularPrime ---- *)
  fun testPrimeEnumAndCount () =
    let
      val rng0 = Random.fromSeed 0w42
      val (rp1, rng1) = Prime.randomPrime (rng0, z 1000, NONE)
      val (rp1Again, _) = Prime.randomPrime (rng0, z 1000, NONE)
      val (rp2, _) = Prime.randomPrime (rng1, z 1000, NONE)
      val (rpCong1, _) = Prime.randomPrime (Random.fromSeed 0w123, z 10000, SOME (z 1, z 4))
      val (rpCong3, _) = Prime.randomPrime (Random.fromSeed 0w123, z 10000, SOME (z 3, z 4))
      val (rpCong2, _) = Prime.randomPrime (Random.fromSeed 0w77, z 100, SOME (z 2, z 6))
      val (rpBig, _) = Prime.randomPrime (Random.fromSeed 0w999, zpow2 80, SOME (z 7, z 10))

      val regularPrimes = [z 3, z 5, z 7, z 11, z 13, z 17, z 19, z 23, z 29, z 31,
                           z 41, z 43, z 47, z 53, z 61, z 71, z 73, z 79, z 83, z 89, z 97]
      val irregularPrimes = [z 37, z 59, z 67, z 101, z 103, z 131, z 149, z 157]
    in
      (* nextPrime & precPrime *)
      Expect.eq IntInf.toString ("nextPrime-neg", z 2, fn () => Prime.nextPrime (z ~10));
      Expect.eq IntInf.toString ("nextPrime-0", z 2, fn () => Prime.nextPrime (z 0));
      Expect.eq IntInf.toString ("nextPrime-1", z 2, fn () => Prime.nextPrime (z 1));
      Expect.eq IntInf.toString ("nextPrime-2", z 2, fn () => Prime.nextPrime (z 2));
      Expect.eq IntInf.toString ("nextPrime-3", z 3, fn () => Prime.nextPrime (z 3));
      Expect.eq IntInf.toString ("nextPrime-4", z 5, fn () => Prime.nextPrime (z 4));
      Expect.eq IntInf.toString ("nextPrime-14", z 17, fn () => Prime.nextPrime (z 14));
      Expect.eq IntInf.toString ("nextPrime-2p64m58", zs "18446744073709551629",
        fn () => Prime.nextPrime (zs "18446744073709551558"));
      Expect.eq IntInf.toString ("nextPrime-2p128", zs "340282366920938463463374607431768211507",
        fn () => Prime.nextPrime (zpow2 128));

      Expect.that ("precPrime-neg", Prime.precPrime (z ~5) = NONE);
      Expect.that ("precPrime-0", Prime.precPrime (z 0) = NONE);
      Expect.that ("precPrime-1", Prime.precPrime (z 1) = NONE);
      Expect.that ("precPrime-2", Prime.precPrime (z 2) = SOME (z 2));
      Expect.that ("precPrime-3", Prime.precPrime (z 3) = SOME (z 3));
      Expect.that ("precPrime-4", Prime.precPrime (z 4) = SOME (z 3));
      Expect.that ("precPrime-16", Prime.precPrime (z 16) = SOME (z 13));
      Expect.that ("precPrime-17", Prime.precPrime (z 17) = SOME (z 17));
      Expect.that ("precPrime-2p64", Prime.precPrime (zpow2 64) = SOME (zs "18446744073709551557"));

      (* nthPrime *)
      Expect.eq IntInf.toString ("nthPrime-1", z 2, fn () => Prime.nthPrime 1);
      Expect.eq IntInf.toString ("nthPrime-2", z 3, fn () => Prime.nthPrime 2);
      Expect.eq IntInf.toString ("nthPrime-10", z 29, fn () => Prime.nthPrime 10);
      Expect.eq IntInf.toString ("nthPrime-100", z 541, fn () => Prime.nthPrime 100);
      Expect.eq IntInf.toString ("nthPrime-1000", z 7919, fn () => Prime.nthPrime 1000);
      Expect.eq IntInf.toString ("nthPrime-10000", z 104729, fn () => Prime.nthPrime 10000);
      expectMathError ("nthPrime-0", MathError.Domain, fn () => Prime.nthPrime 0);
      expectMathError ("nthPrime-neg", MathError.Domain, fn () => Prime.nthPrime ~3);

      (* firstPrimes *)
      Expect.equal (fn (a, b) => a = b, intVecShow) ("firstPrimes-0",
        Vector.fromList [], fn () => Prime.firstPrimes 0);
      Expect.equal (fn (a, b) => a = b, intVecShow) ("firstPrimes-1",
        Vector.fromList [z 2], fn () => Prime.firstPrimes 1);
      Expect.equal (fn (a, b) => a = b, intVecShow) ("firstPrimes-10",
        Vector.fromList [z 2, z 3, z 5, z 7, z 11, z 13, z 17, z 19, z 23, z 29],
        fn () => Prime.firstPrimes 10);

      (* primesInRange *)
      Expect.equal (fn (a, b) => a = b, intVecShow) ("primesInRange-empty",
        Vector.fromList [], fn () => Prime.primesInRange (z 10, z 5));
      Expect.equal (fn (a, b) => a = b, intVecShow) ("primesInRange-neg-to-5",
        Vector.fromList [z 2, z 3, z 5], fn () => Prime.primesInRange (z ~10, z 5));
      Expect.equal (fn (a, b) => a = b, intVecShow) ("primesInRange-2-2",
        Vector.fromList [z 2], fn () => Prime.primesInRange (z 2, z 2));
      Expect.equal (fn (a, b) => a = b, intVecShow) ("primesInRange-100-120",
        Vector.fromList [z 101, z 103, z 107, z 109, z 113],
        fn () => Prime.primesInRange (z 100, z 120));
      Expect.equal (fn (a, b) => a = b, intVecShow) ("primesInRange-10p10",
        Vector.fromList [zs "10000000019", zs "10000000033", zs "10000000061",
                         zs "10000000069", zs "10000000097"],
        fn () => Prime.primesInRange (zs "10000000000", zs "10000000100"));

      (* primePi *)
      Expect.eq IntInf.toString ("primePi-neg", z 0, fn () => Prime.primePi (z ~10));
      Expect.eq IntInf.toString ("primePi-0", z 0, fn () => Prime.primePi (z 0));
      Expect.eq IntInf.toString ("primePi-1", z 0, fn () => Prime.primePi (z 1));
      Expect.eq IntInf.toString ("primePi-2", z 1, fn () => Prime.primePi (z 2));
      Expect.eq IntInf.toString ("primePi-10", z 4, fn () => Prime.primePi (z 10));
      Expect.eq IntInf.toString ("primePi-100", z 25, fn () => Prime.primePi (z 100));
      Expect.eq IntInf.toString ("primePi-1000", z 168, fn () => Prime.primePi (z 1000));
      Expect.eq IntInf.toString ("primePi-1e5", z 9592, fn () => Prime.primePi (z 100000));
      Expect.eq IntInf.toString ("primePi-1e6", z 78498, fn () => Prime.primePi (z 1000000));
      Expect.eq IntInf.toString ("primePi-1e7", z 664579, fn () => Prime.primePi (z 10000000));
      Expect.eq IntInf.toString ("primePi-1e8", z 5761455, fn () => Prime.primePi (z 100000000));
      Expect.eq IntInf.toString ("primePi-1e9", z 50847534, fn () => Prime.primePi (z 1000000000));

      (* randomPrime *)
      Expect.eq IntInf.toString ("randomPrime-deterministic", rp1, fn () => rp1Again);
      Expect.that ("randomPrime-range-and-prime",
        IntInf.>= (rp1, z 2) andalso IntInf.< (rp1, z 1000) andalso Prime.isPrime rp1);
      Expect.that ("randomPrime-advances-rng",
        IntInf.>= (rp2, z 2) andalso IntInf.< (rp2, z 1000) andalso Prime.isPrime rp2);
      Expect.that ("randomPrime-cong-1mod4",
        IntInf.< (rpCong1, z 10000) andalso Prime.isPrime rpCong1 andalso IntInf.mod (rpCong1, z 4) = z 1);
      Expect.that ("randomPrime-cong-3mod4",
        IntInf.< (rpCong3, z 10000) andalso Prime.isPrime rpCong3 andalso IntInf.mod (rpCong3, z 4) = z 3);
      Expect.that ("randomPrime-cong-neg1mod6",
        let
          val (p, _) = Prime.randomPrime (Random.fromSeed 0w77, z 10000, SOME (z ~1, z 6))
        in
          IntInf.< (p, z 10000) andalso Prime.isPrime p andalso IntInf.mod (p, z 6) = z 5
        end);
      Expect.eq IntInf.toString ("randomPrime-cong-2mod6", z 2, fn () => rpCong2);
      Expect.that ("randomPrime-80bit-cong-7mod10",
        IntInf.< (rpBig, zpow2 80) andalso Prime.isPrime rpBig andalso IntInf.mod (rpBig, z 10) = z 7);
      expectMathError ("randomPrime-bound-2", MathError.Domain,
        fn () => Prime.randomPrime (rng0, z 2, NONE));
      expectMathError ("randomPrime-bound-0", MathError.Domain,
        fn () => Prime.randomPrime (rng0, z 0, NONE));
      expectMathError ("randomPrime-bound-neg", MathError.Domain,
        fn () => Prime.randomPrime (rng0, z ~5, NONE));
      expectMathError ("randomPrime-cong-q0", MathError.Domain,
        fn () => Prime.randomPrime (rng0, z 100, SOME (z 1, z 0)));
      expectMathError ("randomPrime-cong-even", MathError.Domain,
        fn () => Prime.randomPrime (rng0, z 100, SOME (z 0, z 4)));
      expectMathError ("randomPrime-cong-noncoprime", MathError.Domain,
        fn () => Prime.randomPrime (rng0, z 100, SOME (z 4, z 6)));
      expectMathError ("randomPrime-cong-empty-below-bound", MathError.Domain,
        fn () => Prime.randomPrime (rng0, z 11, SOME (z 1, z 10)));
      expectMathError ("randomPrime-cong-bound-le-a0", MathError.Domain,
        fn () => Prime.randomPrime (rng0, z 5, SOME (z 7, z 10)));
      Expect.eq IntInf.toString ("randomPrime-cong-7mod10-lt10", z 7,
        fn () => #1 (Prime.randomPrime (rng0, z 10, SOME (z 7, z 10))));

      (* isRegularPrime *)
      List.app
        (fn p => Expect.that ("isRegularPrime-true-" ^ IntInf.toString p, Prime.isRegularPrime p))
        regularPrimes;
      List.app
        (fn p => Expect.that ("isRegularPrime-false-" ^ IntInf.toString p, not (Prime.isRegularPrime p)))
        irregularPrimes;
      List.app
        (fn x => expectMathError ("isRegularPrime-NotPrime-" ^ IntInf.toString x,
                   MathError.NotPrime, fn () => Prime.isRegularPrime x))
        [z ~5, z 0, z 1, z 2, z 4, z 9, z 15, z 561]
    end

  (* ---- 4. FactorInt: multi-stage factoring, options, provenance, rational ---- *)
  fun testFactoring () =
    let
      (* Semiprimes targeting Rho, SQUFOF (~25d), ECM (~36d unbalanced), MPQS (~42-46d balanced) *)
      val rhoN = IntInf.* (zs "104729", zs "1299709")
      val squfofN = zs "3141592653723522113490439" (* 1000000000039 * 3141592653601, 25d *)
      val ecmN = zs "314159265359076713234561283590397313" (* 100000000000031 * 3141592653589793238623, 36d *)
      val mpqsN42 = zs "31415926535897932398352211349000193630579" (* 100000000000000000039 * 314159265358979323861, 41d *)
      val mpqsN46 = zs "314159265358979324235879082000167688448944451" (* 10000000000000000012387 * 31415926535897932384673, 45d *)

      (* Big auxiliary prime for extraPrimes *)
      val bigAuxP = zs "1606938044258990275541962092341162602522202993782792835301611" (* nextprime(2^200) *)
      val extraN = IntInf.* (IntInf.* (z 12, bigAuxP), zs "104729")
      val extraOpts : FactorInt.opts = {
        prove = true,
        trialLimit = NONE,
        extraPrimes = [bigAuxP],
        budget = MathBudget.default
      }

      (* Partial trialLimit *)
      val bigCof = IntInf.* (zs "1000003", zs "1000033")
      val trialN = IntInf.* (z 360, bigCof)
      val trialOpts : FactorInt.opts = {
        prove = false,
        trialLimit = SOME (z 100),
        extraPrimes = [],
        budget = MathBudget.default
      }

      (* strict16MiB Budget rejection on oversized semiprime *)
      val oversizedSemi = IntInf.* (IntInf.+ (zpow2 65537, z 1), z 3) (* > 65536 bits *)
      val oversizedBalanced =
        IntInf.* (zs "1606938044258990275541962092341162602522202993782792835301611",
                  zs "1684996666696914987166688442938726917102321526408785780068975640793")
      val strictOpts : FactorInt.opts = {
        prove = false,
        trialLimit = NONE,
        extraPrimes = [],
        budget = MathBudget.strict16MiB
      }

      (* Rational factorization *)
      val rPos = R.make (z 360, z 1001)  (* 2^3 * 3^2 * 5 * 7^-1 * 11^-1 * 13^-1 *)
      val rNeg = R.make (z ~18, z 25)    (* -1 * 2 * 3^2 * 5^-2 *)
    in
      (* Zero and units *)
      let
        val f1 = FactorInt.factorInt (z 1)
        val fm1 = FactorInt.factorInt (z ~1)
        val f1p = FactorInt.factorIntProven (z 1)
      in
        Expect.eq Int.toString ("factorInt-0-sign", 0, fn () => #sign (FactorInt.factorInt (z 0)));
        Expect.check ("factorInt-0-factors", fn () => #factors (FactorInt.factorInt (z 0)) = []);
        Expect.eq IntInf.toString ("factorBack-0", z 0, fn () => FactorInt.factorBack (FactorInt.factorInt (z 0)));
        Expect.eq Int.toString ("factorInt-1-sign", 1, fn () => #sign f1);
        Expect.that ("factorInt-1-factors", #factors f1 = []);
        Expect.eq IntInf.toString ("factorBack-1", z 1, fn () => FactorInt.factorBack f1);
        Expect.eq Int.toString ("factorInt-~1-sign", ~1, fn () => #sign fm1);
        Expect.that ("factorInt-~1-factors", #factors fm1 = []);
        Expect.eq IntInf.toString ("factorBack-~1", z ~1, fn () => FactorInt.factorBack fm1);
        Expect.that ("factorIntProven-1", #provenance f1p = MathError.Proven)
      end;

      (* Small and negative *)
      checkCompleteFactorization ("small-360", z 360, fn () => FactorInt.factorInt (z 360), false);
      checkCompleteFactorization ("small-neg-720720", z ~720720, fn () => FactorInt.factorInt (z ~720720), false);
      checkCompleteFactorization ("fermat-2p32+1", IntInf.+ (zpow2 32, z 1),
        fn () => FactorInt.factorIntProven (IntInf.+ (zpow2 32, z 1)), true);
      checkCompleteFactorization ("proven-360", z 360, fn () => FactorInt.factorIntProven (z 360), true);

      (* Multi-stage factoring *)
      checkCompleteFactorization ("rho-13d", rhoN, fn () => FactorInt.factorInt rhoN, false);
      checkCompleteFactorization ("squfof-25d", squfofN, fn () => FactorInt.factorInt squfofN, false);
      checkCompleteFactorization ("ecm-36d", ecmN, fn () => FactorInt.factorInt ecmN, false);
      checkCompleteFactorization ("mpqs-42d", mpqsN42, fn () => FactorInt.factorInt mpqsN42, false);
      checkCompleteFactorization ("mpqs-46d", mpqsN46, fn () => FactorInt.factorInt mpqsN46, false);

      (* Provenance on large factorizations *)
      checkCompleteFactorization ("proven-squfof-25d", squfofN, fn () => FactorInt.factorIntProven squfofN, true);

      (* extraPrimes *)
      checkCompleteFactorization ("extraPrimes-200bit", extraN, fn () => FactorInt.factor extraOpts extraN, true);

      (* trialLimit partial factorization *)
      let
        val trialRes = FactorInt.factor trialOpts trialN
      in
        Expect.eq Int.toString ("trialLimit-sign", 1, fn () => #sign trialRes);
        Expect.eq IntInf.toString ("trialLimit-factorBack", trialN, fn () => FactorInt.factorBack trialRes);
        Expect.that ("trialLimit-cofactor-kept",
          #factors trialRes = [(z 2, 3), (z 3, 2), (z 5, 1), (bigCof, 1)])
      end
      handle MathError.Error e => Expect.fail ("trialLimit raised " ^ MathError.format e);

      (* trialLimit + extraPrimes provenance regression *)
      let
        val regP = zs "1000000007"
        val resProb = FactorInt.factor
          {prove = false, trialLimit = SOME (z 10), extraPrimes = [regP], budget = MathBudget.default}
          regP
        val resProv = FactorInt.factor
          {prove = true, trialLimit = SOME (z 10), extraPrimes = [regP], budget = MathBudget.default}
          regP
      in
        Expect.that ("trialLimit-extraPrimes-probable",
          #factors resProb = [(regP, 1)] andalso #provenance resProb = MathError.Probable);
        Expect.that ("trialLimit-extraPrimes-proven",
          #factors resProv = [(regP, 1)] andalso #provenance resProv = MathError.Proven)
      end
      handle MathError.Error e => Expect.fail ("trialLimit-extraPrimes raised " ^ MathError.format e);

      (* strict16MiB Budget rejection *)
      expectMathError ("budget-strict-bits", MathError.Budget,
        fn () => FactorInt.factor strictOpts oversizedSemi);
      expectMathError ("budget-strict-work", MathError.Budget,
        fn () => FactorInt.factor strictOpts oversizedBalanced);

      (* factorRational *)
      (let
         val fPos = FactorInt.factorRational FactorInt.defaultOpts rPos
         val fNeg = FactorInt.factorRational FactorInt.defaultOpts rNeg
         val fOne = FactorInt.factorRational FactorInt.defaultOpts R.one
         val fNegOne = FactorInt.factorRational FactorInt.defaultOpts (R.fromInt ~1)
       in
         Expect.eq Int.toString ("factorRat-pos-sign", 1, fn () => #sign fPos);
         Expect.that ("factorRat-pos-factors",
           #factors fPos = [(z 2, 3), (z 3, 2), (z 5, 1), (z 7, ~1), (z 11, ~1), (z 13, ~1)]);
         Expect.eq Int.toString ("factorRat-neg-sign", ~1, fn () => #sign fNeg);
         Expect.that ("factorRat-neg-factors",
           #factors fNeg = [(z 2, 1), (z 3, 2), (z 5, ~2)]);
         Expect.that ("factorRat-1", #sign fOne = 1 andalso #factors fOne = []);
         Expect.that ("factorRat-~1", #sign fNegOne = ~1 andalso #factors fNegOne = [])
       end
       handle MathError.Error e => Expect.fail ("factorRational raised " ^ MathError.format e));
      expectMathError ("factorRat-0", MathError.Domain,
        fn () => FactorInt.factorRational FactorInt.defaultOpts R.zero);

      (* factorBackList *)
      Expect.eq IntInf.toString ("factorBackList-empty-NONE", z 1,
        fn () => FactorInt.factorBackList ([], NONE));
      Expect.eq IntInf.toString ("factorBackList-NONE", z 360,
        fn () => FactorInt.factorBackList ([(z 2, 3), (z 3, 2), (z 5, 1)], NONE));
      Expect.eq IntInf.toString ("factorBackList-mod-pos", z 24,
        fn () => FactorInt.factorBackList ([(z 2, 10)], SOME (z 1000)));
      Expect.eq IntInf.toString ("factorBackList-mod-neg-exp", z 4,
        fn () => FactorInt.factorBackList ([(z 2, ~1)], SOME (z 7)));
      Expect.eq IntInf.toString ("factorBackList-mod-mixed", z 7,
        fn () => FactorInt.factorBackList ([(z 2, 3), (z 3, ~2)], SOME (z 11)))
    end
    handle MathError.Error e => Expect.fail ("testFactoring outer raised " ^ MathError.format e)

  (* ---- 5. FactorInt: divisors, divisorsFactored, divisorsLenstra ---- *)
  fun testDivisors () =
    let
      val dFact12 = FactorInt.divisorsFactored (z 12)
      val dFactNeg12 = FactorInt.divisorsFactored (z ~12)

      (* 27-digit Lenstra divisor search: n = p * q * t, s > n^(1/3) *)
      val lp = zs "1000000007"
      val lq = zs "1000000033"
      val lt = zs "1000000087"
      val ln = zs "1000000127000003711000020097"
      val ls = zs "10000000019"
      val lpq = IntInf.* (lp, lq)
      val lpqRem = IntInf.mod (lpq, ls)
    in
      Expect.equal (fn (a, b) => a = b, intVecShow) ("divisors-1",
        Vector.fromList [z 1], fn () => FactorInt.divisors (z 1));
      Expect.equal (fn (a, b) => a = b, intVecShow) ("divisors-~1",
        Vector.fromList [z 1], fn () => FactorInt.divisors (z ~1));
      Expect.equal (fn (a, b) => a = b, intVecShow) ("divisors-12",
        Vector.fromList [z 1, z 2, z 3, z 4, z 6, z 12], fn () => FactorInt.divisors (z 12));
      Expect.equal (fn (a, b) => a = b, intVecShow) ("divisors-~12",
        Vector.fromList [z 1, z 2, z 3, z 4, z 6, z 12], fn () => FactorInt.divisors (z ~12));
      Expect.equal (fn (a, b) => a = b, intVecShow) ("divisors-prime",
        Vector.fromList [z 1, z 97], fn () => FactorInt.divisors (z 97));
      Expect.equal (fn (a, b) => a = b, intVecShow) ("divisors-81",
        Vector.fromList [z 1, z 3, z 9, z 27, z 81], fn () => FactorInt.divisors (z 81));
      Expect.eq Int.toString ("divisors-360-count", 24,
        fn () => Vector.length (FactorInt.divisors (z 360)));
      expectMathError ("divisors-0", MathError.Domain, fn () => FactorInt.divisors (z 0));

      (* divisorsFactored *)
      Expect.eq Int.toString ("divisorsFactored-12-len", 6, fn () => Vector.length dFact12);
      Expect.that ("divisorsFactored-12-consistent",
        List.all (fn (d, f) =>
          FactorInt.factorBack f = d
          andalso isCanonicalPairs (#factors f)
          andalso List.all (fn (p, _) => Prime.isPrime p) (#factors f))
          (vecToList dFact12));
      Expect.equal (fn (a, b) => a = b, intVecShow) ("divisorsFactored-~12-same-divs",
        Vector.map #1 dFact12, fn () => Vector.map #1 dFactNeg12);
      expectMathError ("divisorsFactored-0", MathError.Domain, fn () => FactorInt.divisorsFactored (z 0));

      (* divisorsLenstra *)
      Expect.equal (fn (a, b) => a = b, intListShow) ("divisorsLenstra-1001-1-11",
        [z 1], fn () => FactorInt.divisorsLenstra (z 1001, z 1, z 11));
      Expect.equal (fn (a, b) => a = b, intListShow) ("divisorsLenstra-1001-11-12",
        [z 11, z 143], fn () => FactorInt.divisorsLenstra (z 1001, z 11, z 12));
      Expect.equal (fn (a, b) => a = b, intListShow) ("divisorsLenstra-1001-3-12",
        [], fn () => FactorInt.divisorsLenstra (z 1001, z 3, z 12));
      Expect.equal (fn (a, b) => a = b, intListShow) ("divisorsLenstra-30030-1-100",
        [z 1, z 1001], fn () => FactorInt.divisorsLenstra (z 30030, z 1, z 100));
      Expect.equal (fn (a, b) => a = b, intListShow) ("divisorsLenstra-27d-p",
        [lp], fn () => FactorInt.divisorsLenstra (ln, lp, ls));
      Expect.equal (fn (a, b) => a = b, intListShow) ("divisorsLenstra-27d-pq",
        [lpq], fn () => FactorInt.divisorsLenstra (ln, lpqRem, ls));
      expectMathError ("divisorsLenstra-n0", MathError.Domain,
        fn () => FactorInt.divisorsLenstra (z 0, z 1, z 5));
      expectMathError ("divisorsLenstra-n-neg", MathError.Domain,
        fn () => FactorInt.divisorsLenstra (z ~1001, z 1, z 11));
      expectMathError ("divisorsLenstra-s0", MathError.Domain,
        fn () => FactorInt.divisorsLenstra (z 1001, z 1, z 0));
      expectMathError ("divisorsLenstra-s-neg", MathError.Domain,
        fn () => FactorInt.divisorsLenstra (z 1001, z 1, z ~11))
    end

  (* ---- 6. FactorInt: gcd, gcdExt, halfGcd, lcm, divRem ---- *)
  fun testGcdAndDivRem () =
    let
      val bigA = zs "123456789012345678901234567890"
      val bigB = zs "98765432109876543210987654321"
      val bigG = zs "900000000090000000009"

      val hugeA = IntInf.+ (IntInf.* (bigG, zpow2 400), IntInf.* (bigG, z 3))
      val hugeB = IntInf.+ (IntInf.* (bigG, zpow2 300), IntInf.* (bigG, z 5))

      fun checkGcdExt (label : string, a : IntInf.int, b : IntInf.int) : unit =
        let
          val {g, u, v} = FactorInt.gcdExt (a, b)
          val g0 = FactorInt.gcd (a, b)
          val lhs = IntInf.+ (IntInf.* (u, a), IntInf.* (v, b))
        in
          Expect.eq IntInf.toString (label ^ "-g", g0, fn () => g);
          Expect.that (label ^ "-nonneg", IntInf.>= (g, z 0));
          Expect.eq IntInf.toString (label ^ "-bezout", g, fn () => lhs)
        end

      fun checkHalfGcd (label : string, a0 : IntInf.int, b0 : IntInf.int) : unit =
        let
          val {m00, m01, m10, m11, a, b} = FactorInt.halfGcd (a0, b0)
          val det = IntInf.- (IntInf.* (m00, m11), IntInf.* (m01, m10))
          val aPrime = IntInf.+ (IntInf.* (m00, a0), IntInf.* (m01, b0))
          val bPrime = IntInf.+ (IntInf.* (m10, a0), IntInf.* (m11, b0))
        in
          Expect.that (label ^ "-unimodular", det = z 1 orelse det = z ~1);
          Expect.eq IntInf.toString (label ^ "-mat-a", a, fn () => aPrime);
          Expect.eq IntInf.toString (label ^ "-mat-b", b, fn () => bPrime);
          Expect.eq IntInf.toString (label ^ "-gcd-inv",
            FactorInt.gcd (a0, b0), fn () => FactorInt.gcd (a, b))
        end

      val halfBig = FactorInt.halfGcd (bigA, bigB)
    in
      (* gcd *)
      Expect.eq IntInf.toString ("gcd-0-0", z 0, fn () => FactorInt.gcd (z 0, z 0));
      Expect.eq IntInf.toString ("gcd-0-neg7", z 7, fn () => FactorInt.gcd (z 0, z ~7));
      Expect.eq IntInf.toString ("gcd-neg48-18", z 6, fn () => FactorInt.gcd (z ~48, z 18));
      Expect.eq IntInf.toString ("gcd-big", bigG, fn () => FactorInt.gcd (bigA, bigB));
      Expect.eq IntInf.toString ("gcd-huge-lehmer", bigG, fn () => FactorInt.gcd (hugeA, hugeB));

      (* gcdExt *)
      checkGcdExt ("gcdExt-0-0", z 0, z 0);
      checkGcdExt ("gcdExt-0-neg7", z 0, z ~7);
      checkGcdExt ("gcdExt-neg48-18", z ~48, z 18);
      checkGcdExt ("gcdExt-17-neg5", z 17, z ~5);
      checkGcdExt ("gcdExt-neg17-neg5", z ~17, z ~5);
      checkGcdExt ("gcdExt-big", bigA, bigB);
      checkGcdExt ("gcdExt-huge", hugeA, hugeB);

      (* halfGcd *)
      checkHalfGcd ("halfGcd-17-5", z 17, z 5);
      checkHalfGcd ("halfGcd-neg17-5", z ~17, z 5);
      checkHalfGcd ("halfGcd-0-0", z 0, z 0);
      checkHalfGcd ("halfGcd-0-neg7", z 0, z ~7);
      checkHalfGcd ("halfGcd-big", bigA, bigB);
      checkHalfGcd ("halfGcd-huge", hugeA, hugeB);
      Expect.that ("halfGcd-big-reduces",
        IntInf.< (IntInf.abs (#a halfBig), IntInf.abs bigA)
        andalso IntInf.< (IntInf.abs (#b halfBig), IntInf.abs bigB));

      (* lcm *)
      Expect.eq IntInf.toString ("lcm-0-0", z 0, fn () => FactorInt.lcm (z 0, z 0));
      Expect.eq IntInf.toString ("lcm-0-neg5", z 0, fn () => FactorInt.lcm (z 0, z ~5));
      Expect.eq IntInf.toString ("lcm-neg6-15", z 30, fn () => FactorInt.lcm (z ~6, z 15));
      Expect.eq IntInf.toString ("lcm-big-id",
        IntInf.abs (IntInf.* (bigA, bigB)),
        fn () => IntInf.* (FactorInt.gcd (bigA, bigB), FactorInt.lcm (bigA, bigB)));

      (* divRem: all sign quadrants matching PARI divrem *)
      List.app
        (fn (a, b, eq, er) =>
          let
            val (qv, rv) = FactorInt.divRem (a, b)
            val tag = "divRem-" ^ IntInf.toString a ^ "/" ^ IntInf.toString b
          in
            Expect.eq IntInf.toString (tag ^ "-q", eq, fn () => qv);
            Expect.eq IntInf.toString (tag ^ "-r", er, fn () => rv);
            Expect.eq IntInf.toString (tag ^ "-id", a, fn () => IntInf.+ (IntInf.* (qv, b), rv))
          end)
        [(z 7, z 3, z 2, z 1),
         (z ~7, z 3, z ~3, z 2),
         (z 7, z ~3, z ~2, z 1),
         (z ~7, z ~3, z 3, z 2),
         (z 0, z 5, z 0, z 0),
         (z 0, z ~5, z 0, z 0),
         (z 6, z ~3, z ~2, z 0),
         (z ~6, z ~3, z 2, z 0)];

      expectMathError ("divRem-0", MathError.DivByZero, fn () => FactorInt.divRem (z 5, z 0))
    end

  (* ---- 7. Audit regression tests ---- *)
  fun testAuditRegressions () =
    let
      fun checkExt (label : string, a : IntInf.int, b : IntInf.int) : unit =
        let
          val {g, u, v} = FactorInt.gcdExt (a, b)
          val g0 = FactorInt.gcd (a, b)
          val lhs = IntInf.+ (IntInf.* (u, a), IntInf.* (v, b))
        in
          Expect.eq IntInf.toString (label ^ "-g", g0, fn () => g);
          Expect.that (label ^ "-nonneg", IntInf.>= (g, z 0));
          Expect.eq IntInf.toString (label ^ "-bezout", g, fn () => lhs)
        end

      (* Lehmer gcdExt when bitLength r1 >> bitLength r0 (previously overflowed IntLarge) *)
      val smallBig = IntInf.+ (zpow2 260, z 3)
      val hugeBig = IntInf.+ (zpow2 400, z 7)
      val () = checkExt ("gcdExt-asymmetric-260-400", smallBig, hugeBig)
      val () = checkExt ("gcdExt-asymmetric-neg", IntInf.~ smallBig, hugeBig)

      (* primePi and firstPrimes budget guards *)
      val () = expectMathError ("primePi-budget-1e15", MathError.Budget,
        fn () => Prime.primePi (zs "1000000000000000"))
      val () = expectMathError ("firstPrimes-budget-60M", MathError.Budget,
        fn () => Prime.firstPrimes 60000000)

      (* primesInRange large-hi odd-only fallback *)
      val p12 = Prime.primesInRange (zs "1000000000001", zs "1000000000100")
      val p12Exp =
        Vector.fromList [zs "1000000000039", zs "1000000000061", zs "1000000000063", zs "1000000000091"]
      val () = Expect.that ("primesInRange-1e12-fallback", p12 = p12Exp)

      (* nthPrime beyond smallPrimeBound with hoisted wheelTbl *)
      val () = Expect.eq IntInf.toString ("nthPrime-5000", z 48611, fn () => Prime.nthPrime 5000)
      val () = Expect.eq IntInf.toString ("nthPrime-10000", z 104729, fn () => Prime.nthPrime 10000)

      (* isRegularPrime single-inversion regression *)
      val () = Expect.eq Bool.toString ("isRegularPrime-149", false, fn () => Prime.isRegularPrime (z 149))
      val () = Expect.eq Bool.toString ("isRegularPrime-157", false, fn () => Prime.isRegularPrime (z 157))
      val () = Expect.eq Bool.toString ("isRegularPrime-163", true, fn () => Prime.isRegularPrime (z 163))
    in
      ()
    end

  val tests =
    Test.describe "math/nt/prime_factor"
      [Test.it "prime-testing" testPrimeTesting,
       Test.it "prime-sqrt-mod" testPrimeSqrtMod,
       Test.it "prime-certs" testPrimeCerts,
       Test.it "prime-enum-count" testPrimeEnumAndCount,
       Test.it "factor-int-rational" testFactoring,
       Test.it "divisors" testDivisors,
       Test.it "gcd-halfgcd-divrem" testGcdAndDivRem,
       Test.it "audit-regressions" testAuditRegressions]
end

structure PrimeFactorTestMain =
  Main (struct val name = "math/nt/prime_factor" val tests = PrimeFactorTest.tests end)
val () = PrimeFactorTestMain.main ()
