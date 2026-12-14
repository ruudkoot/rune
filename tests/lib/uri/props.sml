(* libraries: test/unit random unicode *)
(* Uri: property-style checks for RFC 3986/3987 parse/toString round-trips,
   iriToUri soundness and resolve idempotence. *)
structure UriProps =
struct
  val check = Expect.that

  val segChars = "abcdefghijklmnopqrstuvwxyz0123456789-._~"

  fun drawSeg (g, allowUnicode) =
    let
      val (n, g) = Random.int (1, 8) g
      fun go (0, g, acc) = (String.concat (List.rev acc), g)
        | go (k, g, acc) =
            let val (u, g) = if allowUnicode then Random.int (0, 4) g else (1, g)
            in
              if u = 0 then
                let val (cp, g) = Random.int (0x00C0, 0x024F) g
                in go (k - 1, g, Utf8.encode cp :: acc) end
              else
                let val (idx, g) = Random.int (0, size segChars - 1) g
                in go (k - 1, g, String.str (String.sub (segChars, idx)) :: acc) end
            end
    in
      go (n, g, [])
    end

  fun drawPath (g, allowUnicode) =
    let
      val (segs, g) = Random.int (1, 4) g
      fun go (0, g, acc) = ("/" ^ String.concatWith "/" (List.rev acc), g)
        | go (k, g, acc) =
            let
              val (kind, g) = Random.int (0, 5) g
              val (seg, g) =
                case kind of
                  0 => (".", g)
                | 1 => ("..", g)
                | _ => drawSeg (g, allowUnicode)
            in
              go (k - 1, g, seg :: acc)
            end
    in
      go (segs, g, [])
    end

  fun iriToUriValid () =
    let
      fun go (0, _) = true
        | go (k, g) =
            let
              val (host, g) = drawSeg (g, false)
              val (path, g) = drawPath (g, true)
              val (q, g) = drawSeg (g, true)
              val raw = "https://" ^ host ^ ".example" ^ path ^ "?" ^ q
              val iri = Uri.parse (Uri.Rfc3987, raw)
              val ascii = Uri.iriToUri iri
              val resolved = Uri.resolve {base = iri, reference = Uri.parse (Uri.Rfc3987, "")}
              val resolved2 = Uri.resolve {base = resolved, reference = Uri.parse (Uri.Rfc3987, "")}
            in
              Uri.toString iri = raw
              andalso Uri.isValid (Uri.Rfc3986, Uri.toString ascii)
              andalso Uri.toString resolved = Uri.toString resolved2
              andalso go (k - 1, g)
            end
    in
      check ("random IRIs round-trip, convert to valid URIs and resolve idempotently",
             go (300, Random.fromSeed 0w773311))
    end

  fun percentRoundTrip () =
    let
      fun drawBytes (0, g, acc) = (String.implode (List.rev acc), g)
        | drawBytes (k, g, acc) =
            let val (b, g) = Random.int (0, 255) g
            in drawBytes (k - 1, g, Char.chr b :: acc) end
      fun go (0, _) = true
        | go (k, g) =
            let
              val (n, g) = Random.int (0, 32) g
              val (s, g) = drawBytes (n, g, [])
              val e1 = Uri.encodeForUri s
              val e2 = Uri.escapeHtmlUri s
              val e3 = Uri.percentEncode (fn _ => false) s
              val ok1 = Uri.percentDecode e1 = SOME s
              val ok2 =
                Uri.escapeHtmlUri e2 = e2
                andalso CharVector.all (fn c => Char.ord c >= 0x20 andalso Char.ord c <= 0x7E) e2
                andalso (CharVector.exists (fn c => c = #"%") s orelse Uri.percentDecode e2 = SOME s)
              val ok3 = Uri.percentDecode e3 = SOME s andalso size e3 = 3 * n
              val okChars1 = CharVector.all (fn c => Uri.isUnreserved c orelse c = #"%") e1
            in
              ok1 andalso ok2 andalso ok3 andalso okChars1 andalso go (k - 1, g)
            end
    in
      check ("random byte strings round-trip through percentEncode/encodeForUri/escapeHtmlUri/percentDecode",
             go (300, Random.fromSeed 0w884422))
    end

  fun idnaHostRoundTrip () =
    let
      val hosts = [
        "example.org", "B\195\188cher.de", "fa\195\159.de",
        "\230\151\165\230\156\172\232\170\158.jp", "xn--bcher-kva.de"
      ]
      fun okHost h =
        let
          val u = Uri.parse (Uri.Rfc3987, "https://" ^ h ^ "/caf\195\169")
          val a = Uri.iriToAsciiUri u
          val a2 = Uri.iriToAsciiUri a
          val disp = Uri.uriToDisplayIri a
          val a3 = Uri.iriToAsciiUri disp
        in
          Uri.isValid (Uri.Rfc3986, Uri.toString a)
          andalso Uri.toString a = Uri.toString a2
          andalso Uri.toString a = Uri.toString a3
        end
    in
      check ("iriToAsciiUri / uriToDisplayIri idempotence and round-trip",
             List.all okHost hosts)
    end

  val tests =
    Test.describe "uri/props"
      [Test.it "iri-to-uri-and-resolve" iriToUriValid,
       Test.it "percent-roundtrip" percentRoundTrip,
       Test.it "idna-host-roundtrip" idnaHostRoundTrip]
end

structure UriPropsMain = Main (struct val name = "uri/props" val tests = UriProps.tests end)
val () = UriPropsMain.main ()
