(* libraries: test/unit *)
(* M9 differential oracle against examples/benchmarks/fxp's deterministic XML
   workload generator: verifies exact start-element, end-element and attribute
   counts match fxp's smoke (79 79 131) and normal (11362 11362 17000) oracles. *)
structure XmlFxpDiffTests =
struct
  val check = Expect.that

  val words = Vector.fromList
    ["alpha","beta","gamma","delta","epsilon","zeta","eta","theta","iota","kappa",
     "lambda","mu","nu","xi","omicron","pi","rho","sigma","tau","upsilon","phi","chi","psi","omega"]
  val tags = Vector.fromList ["section","para","list","item","note","em","code","ref"]
  val attributes = Vector.fromList ["href","id","class","rel","n"]

  fun generateWorkload (target : int) : string =
    let
      val seed = ref (0w12345 : Word32.word)
      fun rnd n =
        (seed := Word32.andb (Word32.+ (Word32.* (!seed, 0w1103515245), 0w12345), 0wx7fffffff);
         Word32.toInt (Word32.>> (!seed, 0w16)) mod n)
      fun word () = Vector.sub (words, rnd 24)
      fun attrs () =
        let
          val count = rnd 4
          val offset = rnd 5
          fun loop (0, _, acc) = String.concat (List.rev acc)
            | loop (k, i, acc) =
                let val t = " " ^ Vector.sub (attributes, (offset + i) mod 5) ^ "=\"" ^ word () ^ Int.toString (rnd 1000) ^ "\""
                in loop (k - 1, i + 1, t :: acc) end
        in loop (count, 0, []) end
      fun text count =
        let val base = String.concatWith " " (List.tabulate (count, fn _ => word ()))
        in if rnd 4 = 0 then base ^ " &amp; " ^ word () ^ " &lt;x&gt; (c)" else base end
      fun element depth =
        let
          val tag = Vector.sub (tags, rnd 8)
          val tag = if depth = 1 andalso rnd 3 = 0 then "section" else tag
          val at = attrs ()
          val count = rnd 3 + 1
          fun content (0, acc) = String.concat (List.rev acc)
            | content (k, acc) =
                let
                  val part = text (rnd 12 + 1) ^ "\n"
                  val child = if depth < 3 andalso rnd 3 = 0 then element (depth + 1) else ""
                in content (k - 1, child :: part :: acc) end
          val body = content (count, [])
          val title =
            if tag = "section" then
              "<title" ^ attrs () ^ ">\n" ^ text 4 ^ "\n</title>\n"
            else ""
        in
          title ^ "<" ^ tag ^ at ^ ">\n" ^ body ^ "</" ^ tag ^ ">\n"
        end
      val partsRev = ref ["<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<doc>\n"]
      fun loop bytes =
        if bytes >= target then ()
        else
          let val item = element 1
          in partsRev := item :: !partsRev; loop (bytes + size item) end
      val () = loop 0
      val () = partsRev := "</doc>\n" :: !partsRev
    in
      String.concat (List.rev (!partsRev))
    end

  fun countStream (s : string) : int * int * int =
    XmlStream.fold
      (fn (XmlStream.StartElement {attributes, ...}, _, (st, en, at)) => (st + 1, en, at + List.length attributes)
        | (XmlStream.EndElement _, _, (st, en, at)) => (st, en + 1, at)
        | (_, _, acc) => acc)
      (0, 0, 0) (XmlStream.fromString XmlConfig.default s)

  fun testSmokeAndNormal () =
    let
      val smoke = generateWorkload 8192
      val (s1, e1, a1) = countStream smoke
      val normal = generateWorkload 1200000
      val (s2, e2, a2) = countStream normal
    in
      check ("fxp smoke counts (79 79 131)", (s1, e1, a1) = (79, 79, 131));
      check ("fxp normal counts (11362 11362 17000)", (s2, e2, a2) = (11362, 11362, 17000))
    end

  val tests =
    Test.describe "xml/fxp_diff"
      [Test.it "fxp-smoke-and-normal-agreement" testSmokeAndNormal]
end

structure XmlFxpDiffTestsMain = Main (struct val name = "xml/fxp_diff" val tests = XmlFxpDiffTests.tests end)
val () = XmlFxpDiffTestsMain.main ()
