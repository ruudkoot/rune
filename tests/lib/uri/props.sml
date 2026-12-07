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

  val tests =
    Test.describe "uri/props"
      [Test.it "iri-to-uri-and-resolve" iriToUriValid]
end

structure UriPropsMain = Main (struct val name = "uri/props" val tests = UriProps.tests end)
val () = UriPropsMain.main ()
