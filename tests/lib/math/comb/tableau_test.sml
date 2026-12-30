(* libraries: test/unit collections random rational graph graph/exact math/algebra math/nt math/poly math/linalg sparse/exact math/comb *)
(* Unit tests for lib/math/comb Tableau (H158): straight/skew tableaux,
   hook lengths, SYT/SSYT enumeration, RSK bijection, Jeu de Taquin confluence,
   Schutzenberger evacuation/dualEvacuation, Knuth equivalence, and plactic monoid. *)

structure TableauTest =
struct
  structure T = Tableau

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun intListShow (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  fun pairListShow (xs : (int * int) list) : string =
    "[" ^ String.concatWith ", " (List.map (fn (a, b) => "(" ^ Int.toString a ^ "," ^ Int.toString b ^ ")") xs) ^ "]"

  fun allDistinct (eq : 'a * 'a -> bool) (xs : 'a list) : bool =
    case xs of
      [] => true
    | y :: ys => not (List.exists (fn u => eq (u, y)) ys) andalso allDistinct eq ys

  fun allPartitions (n : int) : int list list =
    if n = 0 then [[]]
    else Comb.restrictedPartitions (n, List.tabulate (n, fn i => i + 1))

  fun invPermWord (w : int list) : int list =
    let
      val n = List.length w
      val arr = Array.array (n, 0)
      fun fill (_, []) = ()
        | fill (i, x :: xs) = (Array.update (arr, x - 1, i); fill (i + 1, xs))
    in
      fill (1, w);
      List.tabulate (n, fn i => Array.sub (arr, i))
    end

  fun applyN (0, _, x) = x
    | applyN (k, f, x) = applyN (k - 1, f, f x)

  (* Independent 180-degree rotation + complement + rectify verifier for evacuation *)
  fun evacByRotateRectify (t : T.t) : T.t =
    let
      val sh = T.shape t
    in
      case sh of
        [] => T.empty
      | maxCol :: _ =>
          let
            val nRows = List.length sh
            val hi = List.foldl (fn (row, acc) => List.foldl Int.max acc row) 0 (T.rows t)
            val lo = List.foldl (fn (row, acc) => List.foldl Int.min acc row) hi (T.rows t)
            fun rotRow r' =
              let
                val origR = nRows - 1 - r'
                val origLen = List.nth (sh, origR)
                val innerOff = maxCol - origLen
                val rowEntries =
                  List.tabulate (origLen, fn i =>
                    let
                      val origC = origLen - 1 - i
                      val v = Option.valOf (T.entry (t, origR, origC))
                    in
                      lo + hi - v
                    end)
              in
                (innerOff, rowEntries)
              end
            val built = List.tabulate (nRows, rotRow)
            fun stripZeros [] = []
              | stripZeros (0 :: xs) = stripZeros xs
              | stripZeros ys = ys
            val innerRaw = List.map #1 built
            val inner = List.rev (stripZeros (List.rev innerRaw))
            val skewRows = List.map #2 built
            val skew = T.fromSkew {inner = inner, rows = skewRows}
          in
            T.rectify skew
          end
    end

  (* ---- 1. Construction, inspection, hooks, dimension, enumeration ---- *)
  fun testBasicsAndEnum () =
    let
      val t1 = T.fromRows [[1, 2, 4], [3, 5]]
      val s1 = T.fromSkew {inner = [2, 1], rows = [[1, 2], [2, 3], [1]]}
      val badSsy = T.fromRows [[1, 3, 2], [2, 4]]
      val badCol = T.fromRows [[1, 2], [1, 3]]
    in
      Expect.eq Bool.toString ("empty-isStandard", true, fn () => T.isStandard T.empty);
      Expect.eq Int.toString ("empty-size", 0, fn () => T.size T.empty);
      Expect.eq Bool.toString ("t1-isStandard", true, fn () => T.isStandard t1);
      Expect.eq Bool.toString ("t1-isSemistandard", true, fn () => T.isSemistandard t1);
      Expect.eq Bool.toString ("t1-isStraight", true, fn () => T.isStraight t1);
      Expect.eq Bool.toString ("t1-isSkew", false, fn () => T.isSkew t1);
      Expect.equal (op =, intListShow) ("t1-shape", [3, 2], fn () => T.shape t1);
      Expect.equal (op =, intListShow) ("t1-innerShape", [], fn () => T.innerShape t1);
      Expect.equal (op =, intListShow) ("t1-readingWord", [3, 5, 1, 2, 4], fn () => T.readingWord t1);
      Expect.equal (op =, intListShow) ("t1-columnWord", [3, 1, 5, 2, 4], fn () => T.columnWord t1);
      Expect.equal (op =, intListShow) ("t1-content", [1, 1, 1, 1, 1], fn () => T.content t1);
      Expect.equal (op =, intListShow) ("t1-weight", [1, 1, 1, 1, 1], fn () => T.weight t1);
      Expect.that ("t1-entry-0-2", T.entry (t1, 0, 2) = SOME 4);
      Expect.that ("t1-entry-1-2-NONE", T.entry (t1, 1, 2) = NONE);
      Expect.eq Bool.toString ("t1-conj-invol", true, fn () => T.conjugate (T.conjugate t1) = t1);

      Expect.eq Bool.toString ("s1-isSkew", true, fn () => T.isSkew s1);
      Expect.eq Bool.toString ("s1-isSemistandard", true, fn () => T.isSemistandard s1);
      Expect.eq Bool.toString ("s1-isStandard", false, fn () => T.isStandard s1);
      Expect.equal (op =, intListShow) ("s1-shape", [4, 3, 1], fn () => T.shape s1);
      Expect.equal (op =, intListShow) ("s1-innerShape", [2, 1], fn () => T.innerShape s1);
      Expect.eq Int.toString ("s1-size", 5, fn () => T.size s1);
      Expect.that ("s1-entry-0-1-NONE", T.entry (s1, 0, 1) = NONE);
      Expect.that ("s1-entry-0-2-SOME1", T.entry (s1, 0, 2) = SOME 1);
      Expect.eq Bool.toString ("s1-conj-invol", true, fn () => T.conjugate (T.conjugate s1) = s1);

      Expect.eq Bool.toString ("badSsy-not-ssy", false, fn () => T.isSemistandard badSsy);
      Expect.eq Bool.toString ("badCol-not-ssy", false, fn () => T.isSemistandard badCol);

      expectMathError ("fromRows-ragged", MathError.Domain, fn () => T.fromRows [[1], [2, 3]]);
      expectMathError ("fromRows-nonpos", MathError.Domain, fn () => T.fromRows [[0, 1]]);
      expectMathError ("fromSkew-short-rows", MathError.Domain, fn () => T.fromSkew {inner = [2, 1], rows = [[1]]});

      (* Hook lengths & sum (f^lambda)^2 = n! for n = 0..8 *)
      Expect.eq Int.toString ("hook-321-0-0", 5, fn () => T.hookLength ([3, 2, 1], 0, 0));
      Expect.eq Int.toString ("hook-321-1-1", 1, fn () => T.hookLength ([3, 2, 1], 1, 1));
      Expect.eq IntInf.toString ("dim-321", z 16, fn () => T.dimension [3, 2, 1]);
      Expect.eq IntInf.toString ("dim-42", z 9, fn () => T.dimension [4, 2]);
      expectMathError ("hook-oob", MathError.Domain, fn () => T.hookLength ([3, 2], 1, 2));

      List.app (fn n =>
        let
          val ps = allPartitions n
          val sumSq =
            List.foldl (fn (lam, acc) =>
              let val f = T.dimension lam in IntInf.+ (acc, IntInf.* (f, f)) end)
              (z 0) ps
        in
          Expect.eq IntInf.toString ("sum-dim-sq-" ^ Int.toString n, Comb.factorial n, fn () => sumSq)
        end) [0, 1, 2, 3, 4, 5, 6, 7, 8];

      (* standardTableaux matches dimension for all partitions of n = 0..6 *)
      List.app (fn n =>
        List.app (fn lam =>
          let
            val syts = T.standardTableaux lam
          in
            Expect.eq IntInf.toString ("syt-count-" ^ intListShow lam, T.dimension lam,
              fn () => z (List.length syts));
            Expect.that ("syt-all-valid-" ^ intListShow lam,
              List.all (fn tab => T.isStandard tab andalso T.shape tab = lam andalso T.isStraight tab) syts);
            Expect.that ("syt-all-distinct-" ^ intListShow lam, allDistinct (op =) syts)
          end) (allPartitions n)) [0, 1, 2, 3, 4, 5, 6];

      (* semistandardTableaux matches hook-content formula for all partitions of n = 0..4 and k = 0..4 *)
      List.app (fn n =>
        List.app (fn lam =>
          List.app (fn k =>
            let
              val ss = T.semistandardTableaux (lam, k)
              val cnt = T.semistandardCount (lam, k)
            in
              Expect.eq IntInf.toString ("ssyt-count-" ^ intListShow lam ^ "-k" ^ Int.toString k,
                cnt, fn () => z (List.length ss));
              Expect.that ("ssyt-all-valid",
                List.all (fn tab =>
                  T.isSemistandard tab andalso T.shape tab = lam andalso
                  List.all (fn row => List.all (fn x => x >= 1 andalso x <= k) row) (T.rows tab)) ss);
              Expect.that ("ssyt-all-distinct", allDistinct (op =) ss)
            end) [0, 1, 2, 3, 4]) (allPartitions n)) [0, 1, 2, 3, 4]
    end

  (* ---- 2. RSK round-trip bijection on ALL of S_1..S_5, words, and biwords ---- *)
  fun testRsk () =
    let
      (* Exhaustive check on S_1 .. S_5 (1 + 2 + 6 + 24 + 120 = 153 permutations) *)
      val () = List.app (fn n =>
        let
          val perms = Comb.permutations (List.tabulate (n, fn i => i + 1))
          val pairs =
            List.map (fn w =>
              let
                val (p, q) = T.rsk w
                val back = T.rskInverse (p, q)
                val (pInv, qInv) = T.rsk (invPermWord w)
                val (pRev, qRev) = T.rsk (List.rev w)
              in
                Expect.equal (op =, intListShow) ("rsk-roundtrip-S" ^ Int.toString n, w, fn () => back);
                Expect.that ("rsk-p-standard", T.isStandard p andalso T.isStraight p);
                Expect.that ("rsk-q-standard", T.isStandard q andalso T.isStraight q);
                Expect.equal (op =, intListShow) ("rsk-same-shape", T.shape p, fn () => T.shape q);
                (* Schutzenberger symmetry: RSK(w^-1) = (Q, P) *)
                Expect.that ("rsk-inv-sym", pInv = q andalso qInv = p);
                (* Reversal theorem: RSK(rev w) = (P^T, evac(Q)^T) *)
                Expect.that ("rsk-rev-p", pRev = T.conjugate p);
                Expect.that ("rsk-rev-q", qRev = T.conjugate (T.evacuation q));
                (* Reading word & column word recovery *)
                Expect.that ("rsk-readingWord", #1 (T.rsk (T.readingWord p)) = p);
                Expect.that ("rsk-colWord-knuth", T.knuthEquivalent (T.readingWord p, T.columnWord p));
                (p, q)
              end) perms
        in
          Expect.that ("rsk-bijective-distinct-S" ^ Int.toString n, allDistinct (op =) pairs)
        end) [1, 2, 3, 4, 5]

      (* Empty word *)
      val () =
        let
          val (p0, q0) = T.rsk []
        in
          Expect.that ("rsk-empty", p0 = T.empty andalso q0 = T.empty);
          Expect.equal (op =, intListShow) ("rskInv-empty", [], fn () => T.rskInverse (p0, q0))
        end

      (* Exhaustive words of length 4 over {1, 2, 3} (81 words with repeats) *)
      val words34 =
        let
          fun gen 0 = [[]]
            | gen k =
                let val sub = gen (k - 1)
                in List.concat (List.map (fn a => List.map (fn w => a :: w) sub) [1, 2, 3]) end
        in
          gen 4
        end
      val () = List.app (fn w =>
        let
          val (p, q) = T.rsk w
        in
          Expect.that ("rsk-word-ssy", T.isSemistandard p andalso T.isStandard q);
          Expect.equal (op =, intListShow) ("rsk-word-roundtrip", w, fn () => T.rskInverse (p, q))
        end) words34

      (* Generalized RSK biword round-trip *)
      val biwords = [
        [],
        [(1, 3), (1, 1), (2, 2), (2, 2), (3, 1), (1, 2)],
        [(2, 4), (1, 2), (1, 2), (3, 1), (2, 1), (3, 3), (2, 4)],
        [(1, 1), (1, 1), (1, 1), (2, 1), (2, 1)]
      ]
      fun sortBiword xs =
        ListSort.sort (fn ((a1, b1), (a2, b2)) =>
          case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord) xs
      val () = List.app (fn bw =>
        let
          val (p, q) = T.rskBiword bw
          val back = T.rskBiwordInverse (p, q)
        in
          Expect.that ("rskBiword-ssy", T.isSemistandard p andalso T.isSemistandard q andalso T.shape p = T.shape q);
          Expect.equal (op =, pairListShow) ("rskBiword-roundtrip", sortBiword bw, fn () => back)
        end) biwords

      val () = expectMathError ("rsk-nonpos", MathError.Domain, fn () => T.rsk [1, 0, 2])
    in
      ()
    end

  (* ---- 3. Jeu de Taquin confluence, evacuation, dualEvacuation, plactic monoid ---- *)
  fun testJdtEvacPlactic () =
    let
      (* All inner corners of a skew tableau *)
      fun innerCorners (t : T.t) : (int * int) list =
        let
          val inn = T.innerShape t
          val len = List.length inn
          fun go (r, acc) =
            if r >= len then List.rev acc
            else
              let
                val c = List.nth (inn, r) - 1
                val nextIn = if r + 1 < len then List.nth (inn, r + 1) else 0
              in
                if nextIn <= c then go (r + 1, (r, c) :: acc) else go (r + 1, acc)
              end
        in
          go (0, [])
        end

      (* Explore ALL possible inner-corner rectification paths to prove confluence *)
      fun allRectifications (t : T.t) : T.t list =
        case innerCorners t of
          [] => [t]
        | cs => List.concat (List.map (fn corner => allRectifications (T.jeuDeTaquin (t, corner))) cs)

      val skewCases = [
        T.fromSkew {inner = [2, 1], rows = [[1, 2], [2, 3], [1]]},
        T.fromSkew {inner = [2, 1], rows = [[1, 4], [2, 5], [3]]},
        T.fromSkew {inner = [3], rows = [[], [1, 2]]},
        T.fromSkew {inner = [2, 2], rows = [[1], [2], [1, 3]]},
        T.fromSkew {inner = [3, 1, 1], rows = [[1], [1, 2, 3], [2, 4]]}
      ]
      val () = List.app (fn sk =>
        let
          val rect = T.rectify sk
          val fromRsk = #1 (T.rsk (T.readingWord sk))
          val allR = allRectifications sk
        in
          Expect.that ("jdt-rectify-matches-rsk", rect = fromRsk);
          Expect.that ("jdt-confluent-all-paths", List.all (fn r => r = rect) allR)
        end) skewCases

      (* Evacuation & Dual Evacuation on ALL SYTs of n = 0..5 *)
      val () = List.app (fn n =>
        List.app (fn lam =>
          List.app (fn tab =>
            let
              val ev = T.evacuation tab
              val dev = T.dualEvacuation tab
              val evRot = evacByRotateRectify tab
              val promN = applyN (T.size tab, T.promotion, tab)
            in
              Expect.that ("evac-invol", T.evacuation ev = tab);
              Expect.that ("dualEvac-invol", T.dualEvacuation dev = tab);
              Expect.that ("evac-matches-rot-rectify", ev = evRot);
              Expect.that ("evac-preserves-shape-std", T.isStandard ev andalso T.shape ev = lam);
              Expect.that ("dualEvac-preserves-shape-std", T.isStandard dev andalso T.shape dev = lam);
              (* Stanley theorem: evac*(evac(T)) = promotion^n(T) *)
              Expect.that ("stanley-dualEvac-evac-eq-promN", T.dualEvacuation ev = promN)
            end) (T.standardTableaux lam)) (allPartitions n)) [0, 1, 2, 3, 4, 5]

      (* Evacuation & Dual Evacuation on SSYTs of shape [3, 2] over {1, 2, 3} *)
      val () = List.app (fn tab =>
        let
          val ev = T.evacuation tab
          val dev = T.dualEvacuation tab
        in
          Expect.that ("ssyt-evac-invol", T.evacuation ev = tab);
          Expect.that ("ssyt-dualEvac-invol", T.dualEvacuation dev = tab);
          Expect.that ("ssyt-evac-matches-rot", ev = evacByRotateRectify tab)
        end) (T.semistandardTableaux ([3, 2], 3))

      (* Knuth equivalence relations & Plactic monoid *)
      val () = Expect.eq Bool.toString ("knuth-rel1", true, fn () => T.knuthEquivalent ([2, 1, 3], [2, 3, 1]))
      val () = Expect.eq Bool.toString ("knuth-rel1-eq", true, fn () => T.knuthEquivalent ([2, 1, 2], [2, 2, 1]))
      val () = Expect.eq Bool.toString ("knuth-rel2", true, fn () => T.knuthEquivalent ([1, 3, 2], [3, 1, 2]))
      val () = Expect.eq Bool.toString ("knuth-rel2-eq", true, fn () => T.knuthEquivalent ([1, 2, 1], [2, 1, 1]))
      val () = Expect.eq Bool.toString ("knuth-false", false, fn () => T.knuthEquivalent ([1, 2, 3], [3, 2, 1]))

      val ta = T.fromRows [[1, 2], [3]]
      val tb = T.fromRows [[1, 1, 3], [2]]
      val tc = T.fromRows [[2, 3], [3]]
      val () = Expect.that ("plactic-id-left", T.placticProduct (T.empty, ta) = ta)
      val () = Expect.that ("plactic-id-right", T.placticProduct (ta, T.empty) = ta)
      val () = Expect.that ("plactic-assoc",
        T.placticProduct (T.placticProduct (ta, tb), tc) =
        T.placticProduct (ta, T.placticProduct (tb, tc)))
      val () = Expect.that ("plactic-readingWord-hom",
        T.placticProduct (ta, tb) = #1 (T.rsk (T.readingWord ta @ T.readingWord tb)))
    in
      ()
    end

  val tests =
    Test.describe "math/comb/tableau"
      [Test.it "basics-hooks-enumeration" testBasicsAndEnum,
       Test.it "rsk-bijection" testRsk,
       Test.it "jdt-evacuation-plactic" testJdtEvacPlactic]
end

structure TableauTestMain =
  Main (struct val name = "math/comb/tableau" val tests = TableauTest.tests end)
val () = TableauTestMain.main ()
