(* libraries: test/unit test/property *)
(* Properties of lib/net/addr on lib/test/property: text, bytes and the
   mapped form read back; succ and pred; the algebra of prefixes (make,
   split, supernet, fromRange exact, aggregate idempotent and covering
   exactly what it was given, and no more prefixes than it needs); IpSet
   against a model of lists of prefixes, over every address of a small
   universe; and IpTrie's matches against a scan. *)
structure NetAddrProps =
struct
  (* ---- Generators *)

  val w16 = Gen.intRange (0, 65535)

  val w32 : Word32.word Gen.gen =
    Gen.map (fn (hi, lo) => Word32.orb (Word32.<< (Word32.fromInt hi, 0w16), Word32.fromInt lo)) (Gen.pair (w16, w16))

  (* a word that is often 0, all ones, or small *)
  val word : Word32.word Gen.gen =
    Gen.frequency [(4, w32), (3, Gen.return 0w0), (1, Gen.return 0wxFFFFFFFF), (1, Gen.return 0wxFFFF),
                   (1, Gen.map Word32.fromInt (Gen.intRange (0, 300)))]

  val v4 = Gen.map IpAddr.fromWord32 w32

  val v6 =
    Gen.oneOf [Gen.map IpAddr.v6 (Gen.map (fn ((a, b), (c, d)) => (a, b, c, d)) (Gen.pair (Gen.pair (word, word), Gen.pair (word, word)))),
               Gen.map (fn w => IpAddr.v6 (0w0, 0w0, 0wxFFFF, w)) w32,
               Gen.map (fn w => IpAddr.v6 (0w0, 0w0, 0w0, w)) w32,
               Gen.map (fn (w, x) => IpAddr.v6 (0wx20010DB8, 0w0, w, x)) (Gen.pair (word, word))]

  val address = Gen.oneOf [v4, v6]

  val showAddr = IpAddr.toString

  fun width a = case IpAddr.version a of IpAddr.V4 => 32 | IpAddr.V6 => 128

  val prefix =
    Gen.bind address (fn a => Gen.map (fn n => valOf (IpPrefix.make (a, n))) (Gen.intRange (0, width a)))

  (* prefixes in a small universe, 10.0.0.0/24 and 2001:db8::/120, where
     they nest and touch often *)
  val small =
    Gen.map (fn (six, (offset, len)) =>
               if six then valOf (IpPrefix.make (IpAddr.v6 (0wx20010DB8, 0w0, 0w0, Word32.fromInt offset), 96 + len))
               else valOf (IpPrefix.make (IpAddr.v4 (0w10, 0w0, 0w0, Word8.fromInt offset), len)))
            (Gen.pair (Gen.bool, Gen.pair (Gen.intRange (0, 255), Gen.intRange (24, 32))))

  val universe =
    List.tabulate (256, fn i => IpAddr.v4 (0w10, 0w0, 0w0, Word8.fromInt i))
    @ List.tabulate (256, fn i => IpAddr.v6 (0wx20010DB8, 0w0, 0w0, Word32.fromInt i))
    @ [IpAddr.v4 (0w9, 0w255, 0w255, 0w255), IpAddr.v4 (0w10, 0w0, 0w1, 0w0), IpAddr.loopbackV6, IpAddr.anyV4,
       IpAddr.v6 (0wx20010DB8, 0w0, 0w0, 0w256), IpAddr.toMapped (IpAddr.v4 (0w10, 0w0, 0w0, 0w1))]

  fun showPrefixes ps = "[" ^ String.concatWith ", " (List.map IpPrefix.toString ps) ^ "]"

  fun model ps a = List.exists (fn p => IpPrefix.contains (p, a)) ps

  fun insertionSort ps =
    List.foldl (fn (p, acc) =>
                  let fun ins [] = [p]
                        | ins (q :: rest) = if IpPrefix.compare (p, q) = LESS then p :: q :: rest else q :: ins rest
                  in ins acc end) [] ps

  fun sorted [] = true
    | sorted [_] = true
    | sorted (p :: (rest as q :: _)) = IpPrefix.compare (p, q) = LESS andalso sorted rest

  (* no two overlap, and no two are the halves of one prefix *)
  fun minimal ps =
    List.all (fn p => List.all (fn q => p = q orelse
                                        (not (IpPrefix.overlaps (p, q))
                                         andalso (IpPrefix.length p <> IpPrefix.length q
                                                  orelse IpPrefix.supernet p <> IpPrefix.supernet q)))
                               ps) ps

  (* ---- Addresses *)

  fun propText () =
    Prop.forAllGen (address, showAddr) (fn a =>
      Prop.holds (IpAddr.fromString (IpAddr.toString a) = SOME a
                  andalso IpAddr.fromString (IpAddr.toExpandedString a) = SOME a
                  andalso IpAddr.fromStringLegacy (IpAddr.toString a) = SOME a
                  andalso StringCvt.scanString IpAddr.scan (IpAddr.toString a) = SOME a
                  andalso StringCvt.scanString IpAddr.scan (IpAddr.toString a ^ "/x") = SOME a))

  fun propBytes () =
    Prop.forAllGen (address, showAddr) (fn a =>
      Prop.holds (IpAddr.fromBytes (IpAddr.toBytes a) = SOME a
                  andalso Word8Vector.length (IpAddr.toBytes a) = width a div 8
                  andalso (case IpAddr.toWord32 a of
                             SOME w => IpAddr.fromWord32 w = a
                           | NONE => IpAddr.v6 (IpAddr.toWords a) = a)))

  fun propMapped () =
    Prop.forAllGen (address, showAddr) (fn a =>
      Prop.holds (IpAddr.unmap (IpAddr.toMapped a) = IpAddr.unmap a
                  andalso (IpAddr.version a = IpAddr.V6 orelse IpAddr.unmap (IpAddr.toMapped a) = a)
                  andalso IpAddr.version (IpAddr.toMapped a) = IpAddr.V6
                  andalso IpAddr.toWords a = IpAddr.toWords (IpAddr.toMapped a)))

  fun propSuccPred () =
    Prop.forAllGen (address, showAddr) (fn a =>
      Prop.holds ((case IpAddr.succ a of
                     SOME b => IpAddr.pred b = SOME a andalso IpAddr.compare (a, b) = LESS
                               andalso IpAddr.version b = IpAddr.version a
                   | NONE => true)
                  andalso (case IpAddr.pred a of
                             SOME b => IpAddr.succ b = SOME a andalso IpAddr.compare (b, a) = LESS
                           | NONE => true)))

  fun propOrder () =
    Prop.forAllGen (Gen.pair (address, address), fn (a, b) => showAddr a ^ " " ^ showAddr b) (fn (a, b) =>
      let
        fun bytes x = List.map Word8.toInt (Word8Vector.foldr op :: [] (IpAddr.toBytes x))
        fun lex (x :: xs, y :: ys) = if x < y then LESS else if x > y then GREATER else lex (xs, ys)
          | lex _ = EQUAL
        val expected =
          case (IpAddr.version a, IpAddr.version b) of
            (IpAddr.V4, IpAddr.V6) => LESS
          | (IpAddr.V6, IpAddr.V4) => GREATER
          | _ => lex (bytes a, bytes b)
      in
        Prop.holds (IpAddr.compare (a, b) = expected andalso (a = b) = (expected = EQUAL)
                    andalso (a <> b orelse IpAddr.hash a = IpAddr.hash b))
      end)

  (* ---- Prefixes *)

  fun propPrefix () =
    Prop.forAllGen (Gen.pair (address, Gen.intRange (0, 128)), fn (a, n) => showAddr a ^ "/" ^ Int.toString n) (fn (a, n) =>
      case IpPrefix.make (a, n) of
        NONE => Prop.holds (n > width a)
      | SOME p =>
          let
            val first = IpPrefix.first p
            val last = IpPrefix.last p
            fun inc x = IntInf.+ (x, IntInf.fromInt 1)
            fun num x = List.foldl (fn (b, acc) => IntInf.+ (IntInf.* (acc, IntInf.fromInt 256), IntInf.fromInt (Word8.toInt b)))
                                   (IntInf.fromInt 0) (Word8Vector.foldr op :: [] (IpAddr.toBytes x))
          in
            Prop.holds (IpPrefix.contains (p, a) andalso IpPrefix.length p = n
                        andalso IpPrefix.fromString (IpPrefix.toString p) = SOME p
                        andalso IpPrefix.fromStringLoose (showAddr a ^ "/" ^ Int.toString n) = SOME p
                        andalso (IpPrefix.fromString (showAddr a ^ "/" ^ Int.toString n) = SOME p) = (a = first)
                        andalso IpAddr.compare (first, a) <> GREATER andalso IpAddr.compare (a, last) <> GREATER
                        andalso IpPrefix.size p = inc (IntInf.- (num last, num first))
                        andalso IpPrefix.contains (p, last)
                        andalso (case IpAddr.succ last of SOME b => not (IpPrefix.contains (p, b)) | NONE => true)
                        andalso (case IpAddr.pred first of SOME b => not (IpPrefix.contains (p, b)) | NONE => true)
                        andalso (case IpPrefix.split p of
                                   SOME (lo, hi) =>
                                     IpPrefix.subsumes (p, lo) andalso IpPrefix.subsumes (p, hi)
                                     andalso not (IpPrefix.overlaps (lo, hi))
                                     andalso IpPrefix.size lo = IpPrefix.size hi
                                     andalso IpPrefix.supernet lo = SOME p andalso IpPrefix.supernet hi = SOME p
                                     andalso IpPrefix.aggregate [hi, lo] = [p]
                                     andalso IpPrefix.first lo = first andalso IpPrefix.last hi = last
                                   | NONE => n = width a andalso first = last)
                        andalso (case IpPrefix.supernet p of
                                   SOME s => IpPrefix.subsumes (s, p) andalso not (IpPrefix.subsumes (p, s))
                                 | NONE => n = 0))
          end)

  fun propRange () =
    Prop.forAllGen (Gen.pair (address, address), fn (a, b) => showAddr a ^ " " ^ showAddr b) (fn (a, b) =>
      let
        val (lo, hi) = if IpAddr.compare (a, b) = GREATER then (b, a) else (a, b)
        val ps = IpPrefix.fromRange (lo, hi)
        (* consecutive: each begins after the last of the one before *)
        fun chained (p :: (rest as q :: _)) = IpAddr.succ (IpPrefix.last p) = SOME (IpPrefix.first q) andalso chained rest
          | chained _ = true
      in
        if IpAddr.version lo <> IpAddr.version hi then Prop.holds (null ps)
        else
          Prop.holds (not (null ps)
                      andalso IpPrefix.first (hd ps) = lo andalso IpPrefix.last (List.last ps) = hi
                      andalso chained ps andalso sorted ps andalso minimal ps
                      andalso IpPrefix.aggregate ps = ps
                      andalso (lo = hi orelse null (IpPrefix.fromRange (hi, lo))))
      end)

  fun propAggregate () =
    Prop.forAllGen (Gen.list small, showPrefixes) (fn ps =>
      let val qs = IpPrefix.aggregate ps
      in
        Prop.holds (IpPrefix.aggregate qs = qs
                    andalso IpPrefix.aggregate (List.rev ps) = qs
                    andalso sorted qs andalso minimal qs
                    andalso List.all (fn a => model ps a = model qs a) universe
                    andalso List.length qs <= List.length ps)
      end)

  (* ---- Sets *)

  fun propSet () =
    Prop.forAllGen (Gen.pair (Gen.list small, Gen.list small), fn (ps, qs) => showPrefixes ps ^ " " ^ showPrefixes qs)
      (fn (ps, qs) =>
         let
           val s = IpSet.fromPrefixes ps
           val t = IpSet.fromPrefixes qs
           val u = IpSet.union (s, t)
           val i = IpSet.intersection (s, t)
           val d = IpSet.difference (s, t)
           fun agrees (set, f) = List.all (fn a => IpSet.member (set, a) = f a) universe
           fun count f = IntInf.fromInt (List.length (List.filter f universe))
         in
           Prop.holds (agrees (s, model ps) andalso agrees (t, model qs)
                       andalso agrees (u, fn a => model ps a orelse model qs a)
                       andalso agrees (i, fn a => model ps a andalso model qs a)
                       andalso agrees (d, fn a => model ps a andalso not (model qs a))
                       andalso IpSet.toPrefixes s = IpPrefix.aggregate ps
                       andalso sorted (IpSet.toPrefixes u) andalso minimal (IpSet.toPrefixes u)
                       andalso sorted (IpSet.toPrefixes i) andalso minimal (IpSet.toPrefixes i)
                       andalso sorted (IpSet.toPrefixes d) andalso minimal (IpSet.toPrefixes d)
                       andalso IpSet.size u = count (fn a => model ps a orelse model qs a)
                       andalso IpSet.size i = count (fn a => model ps a andalso model qs a)
                       andalso IpSet.union (d, i) = s andalso IpSet.union (s, t) = IpSet.union (t, s)
                       andalso IpSet.isEmpty (IpSet.intersection (d, t))
                       andalso IpSet.fromPrefixes (IpSet.toPrefixes s) = s)
         end)

  (* ---- Tries *)

  fun propTrie () =
    Prop.forAllGen (Gen.pair (Gen.list (Gen.pair (small, Gen.intRange (0, 9))), Gen.list small),
                    fn (kvs, rs) => showPrefixes (List.map #1 kvs) ^ " minus " ^ showPrefixes rs)
      (fn (kvs, rs) =>
         let
           val m = List.foldl (fn ((p, v), m) => IpTrie.insert (m, p, v)) IpTrie.empty kvs
           val m' = List.foldl (fn (p, m) => IpTrie.remove (m, p)) m rs
           (* the model: the last value given each prefix, then those removed *)
           val pairs = List.foldl (fn ((p, v), acc) => (p, v) :: List.filter (fn (q, _) => q <> p) acc) [] kvs
           val pairs' = List.filter (fn (p, _) => not (List.exists (fn r => r = p) rs)) pairs
           fun covering ps a =
             List.foldl (fn ((p, v), acc) => if IpPrefix.contains (p, a) then (p, v) :: acc else acc) [] ps
           fun longestFirst ps =
             List.foldl (fn (x as (p, _), acc) =>
                           let fun ins [] = [x]
                                 | ins ((y as (q, _)) :: rest) =
                                     if IpPrefix.length p > IpPrefix.length q then x :: y :: rest else y :: ins rest
                           in ins acc end) [] ps
           fun agrees (m, ps) =
             IpTrie.size m = List.length ps
             andalso List.all (fn a => IpTrie.matches (m, a) = longestFirst (covering ps a)
                                       andalso IpTrie.longestMatch (m, a)
                                               = (case longestFirst (covering ps a) of x :: _ => SOME x | [] => NONE))
                              universe
             andalso List.all (fn (p, v) => IpTrie.find (m, p) = SOME v) ps
             andalso List.map #1 (IpTrie.foldl (fn (p, v, acc) => acc @ [(p, v)]) [] m)
                     = insertionSort (List.map #1 ps)
         in
           Prop.holds (agrees (m, pairs) andalso agrees (m', pairs')
                       andalso List.all (fn r => IpTrie.find (m', r) = NONE) rs)
         end)

  val tests =
    Test.describe "props"
      [Test.property "text reads back" propText,
       Test.property "bytes and words read back" propBytes,
       Test.property "unmap undoes toMapped" propMapped,
       Test.property "succ and pred" propSuccPred,
       Test.property "compare is the order of the bytes" propOrder,
       Test.property "the algebra of a prefix" propPrefix,
       Test.property "fromRange is exact" propRange,
       Test.property "aggregate is idempotent and exact" propAggregate,
       Test.property "IpSet is its model" propSet,
       Test.property "IpTrie is a scan" propTrie]
end

structure NetAddrPropsMain = Main (struct val name = "net/addr/props" val tests = NetAddrProps.tests end)
val () = NetAddrPropsMain.main ()
