(* libraries: test/unit *)
(* IpAddr and IpPrefix against Python's ipaddress and the C library's
   inet_pton and inet_ntop: the vectors of vectors.txt, which
   gen_vectors.py wrote (docs/plans/lib/net.md, E7). Addresses written,
   expanded and reversed, other texts of them read, text accepted and
   refused, the ends, masks and sizes of prefixes, the prefixes of ranges,
   and aggregation. *)
structure VectorsTest =
struct
  val check = Expect.that

  val path = "tests/lib/net/addr/vectors.txt"

  val rows : string list list option ref = ref NONE

  fun load () =
    case !rows of
      SOME r => r
    | NONE =>
        let
          val stream = TextIO.openIn path
          fun go acc =
            case TextIO.inputLine stream of
              NONE => List.rev acc
            | SOME line =>
                if String.isPrefix "#" line then go acc
                else go (String.tokens Char.isSpace line :: acc)
          val r = go [] before TextIO.closeIn stream
        in rows := SOME r; r end

  fun kind k = List.mapPartial (fn r => case r of x :: rest => if x = k then SOME rest else NONE | [] => NONE) (load ())

  (* every row of the kind `k` passes `ok`, which says why it does not;
     and there are at least `least` of them *)
  fun every (k, least, ok) =
    let
      val rs = kind k
      val failures = List.mapPartial (fn r => case ok r of NONE => NONE
                                                         | SOME why => SOME (String.concatWith " " r ^ ": " ^ why)) rs
      val shown = List.take (failures, Int.min (List.length failures, 10))
    in
      check (k ^ ": at least " ^ Int.toString least ^ " rows (" ^ Int.toString (List.length rs) ^ ")", List.length rs >= least);
      check (k ^ ": " ^ Int.toString (List.length failures) ^ " failures" ^ String.concat (List.map (fn s => "\n  " ^ s) shown),
             null failures)
    end

  fun expect (what, got, wanted) = if got = wanted then NONE else SOME (what ^ " is " ^ got ^ ", not " ^ wanted)

  fun firstOf [] = NONE
    | firstOf (NONE :: rest) = firstOf rest
    | firstOf (SOME x :: _) = SOME x

  fun addresses () =
    every ("addr", 900, fn row =>
      case row of
        [text, expanded, reverse] =>
          (case IpAddr.fromString text of
             NONE => SOME "not read"
           | SOME a =>
               firstOf [expect ("toString", IpAddr.toString a, text),
                        expect ("toExpandedString", IpAddr.toExpandedString a, expanded),
                        expect ("toReverseName", IpAddr.toReverseName a, reverse),
                        if IpAddr.fromString expanded = SOME a then NONE else SOME "the expanded text is another address",
                        if IpAddr.fromBytes (IpAddr.toBytes a) = SOME a then NONE else SOME "the bytes are another address",
                        if IpAddr.fromStringLegacy text = SOME a then NONE else SOME "legacy reads another address"])
      | _ => SOME "malformed row")

  fun spellings () =
    every ("spelling", 1000, fn row =>
      case row of
        [text, canonical] =>
          (case IpAddr.fromString text of
             NONE => SOME "not read"
           | SOME a => expect ("toString", IpAddr.toString a, canonical))
      | _ => SOME "malformed row")

  fun parsing () =
    every ("parse", 600, fn row =>
      case row of
        [text, verdict] =>
          let val read = isSome (IpAddr.fromString text)
          in if read = (verdict = "ok") then NONE else SOME (if read then "read" else "refused") end
      | _ => SOME "malformed row")

  fun prefixes () =
    every ("prefix", 500, fn row =>
      case row of
        [text, first, last, size, mask] =>
          (case IpPrefix.fromString text of
             NONE => SOME "not read"
           | SOME p =>
               firstOf [expect ("toString", IpPrefix.toString p, text),
                        expect ("first", IpAddr.toString (IpPrefix.first p), first),
                        expect ("last", IpAddr.toString (IpPrefix.last p), last),
                        expect ("size", IntInf.toString (IpPrefix.size p), size),
                        expect ("netmask", IpAddr.toString (IpPrefix.netmask p), mask),
                        if IpPrefix.contains (p, IpPrefix.last p) then NONE else SOME "does not contain its last"])
      | _ => SOME "malformed row")

  fun ranges () =
    every ("range", 250, fn row =>
      case row of
        lo :: hi :: ps =>
          (case (IpAddr.fromString lo, IpAddr.fromString hi) of
             (SOME a, SOME b) =>
               expect ("fromRange", String.concatWith " " (List.map IpPrefix.toString (IpPrefix.fromRange (a, b))),
                       String.concatWith " " ps)
           | _ => SOME "not read")
      | _ => SOME "malformed row")

  fun collapses () =
    every ("collapse", 250, fn row =>
      let
        fun split (x :: rest, acc) = if x = "=" then (List.rev acc, rest) else split (rest, x :: acc)
          | split ([], acc) = (List.rev acc, [])
        val (ps, qs) = split (row, [])
        val read = List.mapPartial IpPrefix.fromString ps
      in
        if List.length read <> List.length ps then SOME "not read"
        else expect ("aggregate", String.concatWith " " (List.map IpPrefix.toString (IpPrefix.aggregate read)),
                     String.concatWith " " qs)
      end)

  val tests =
    Test.describe "vectors"
      [Test.it "addresses" addresses, Test.it "other texts" spellings, Test.it "parse" parsing,
       Test.it "prefixes" prefixes, Test.it "ranges" ranges, Test.it "aggregation" collapses]
end

structure VectorsMain = Main (struct val name = "net/addr/vectors" val tests = VectorsTest.tests end)
val () = VectorsMain.main ()
