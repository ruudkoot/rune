(* M6/M12 16 MiB capped-heap adversarial HTML bomb-resistance proof:
   Verifies all 6 HtmlConfig.limits (maxInputBytes, maxTokenBytes,
   maxAttributes, maxElementDepth, maxNodes, maxErrors) are cleanly
   rejected with HtmlPos.HtmlError (#category = HtmlPos.Limit) inside
   --heap-size 16777216 --heap-limit 16777216, plus an O(N) 512 KiB
   attribute & comment stress parse/serialize without OOM or quadratic blowup. *)
structure HtmlBombBound =
struct
  fun raisesLimit (name : string) (f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn HtmlPos.HtmlError e => #category e = HtmlPos.Limit | _ => false
    }

  fun withLim lim f =
    let
      val base =
        HtmlConfig.withCollectErrors false
          (HtmlConfig.withStrictErrors false HtmlConfig.default)
      val cfg = HtmlConfig.withLimits lim base
    in
      f cfg
    end

  fun main () =
    let
      val baseLim : HtmlConfig.limits = {
        maxInputBytes = SOME 8192,
        maxTokenBytes = SOME 512,
        maxAttributes = SOME 16,
        maxElementDepth = SOME 16,
        maxNodes = SOME 64,
        maxErrors = SOME 8
      }

      (* 1. maxInputBytes *)
      val bigInput = "<!DOCTYPE html><html><body><p>" ^ BombHarness.repeatStr ("a", 9000) ^ "</p></body></html>"

      (* 2. maxTokenBytes (giant attribute value & giant comment) *)
      val tokLim : HtmlConfig.limits = {
        maxInputBytes = NONE, maxTokenBytes = SOME 512, maxAttributes = SOME 16,
        maxElementDepth = SOME 16, maxNodes = SOME 64, maxErrors = SOME 8
      }
      val giantAttr = "<!DOCTYPE html><html><body><div title=\"" ^ BombHarness.repeatStr ("x", 1024) ^ "\"></div></body></html>"
      val giantComment = "<!DOCTYPE html><html><body><!--" ^ BombHarness.repeatStr ("c", 1024) ^ "--></body></html>"

      (* 3. maxAttributes *)
      val manyAttrs =
        "<!DOCTYPE html><html><body><div " ^
        String.concatWith " " (List.tabulate (32, fn i => "a" ^ Int.toString i ^ "=\"1\"")) ^
        "></div></body></html>"

      (* 4. maxElementDepth *)
      val deepNested =
        "<!DOCTYPE html><html><body>" ^ BombHarness.repeatStr ("<div>", 30) ^ "x" ^ BombHarness.repeatStr ("</div>", 30) ^ "</body></html>"

      (* 5. maxNodes *)
      val manyNodes =
        "<!DOCTYPE html><html><body>" ^ BombHarness.repeatStr ("<span>a</span>", 50) ^ "</body></html>"

      (* 6. maxErrors (requires collectErrors = true, strictErrors = false) *)
      val errLim : HtmlConfig.limits = {
        maxInputBytes = NONE, maxTokenBytes = SOME 2048, maxAttributes = SOME 64,
        maxElementDepth = SOME 64, maxNodes = SOME 256, maxErrors = SOME 8
      }
      val errCfg =
        HtmlConfig.withLimits errLim
          (HtmlConfig.withStrictErrors false
            (HtmlConfig.withCollectErrors true HtmlConfig.default))
      val manyErrs = "<!DOCTYPE html><html><body>" ^ BombHarness.repeatStr ("<div a=1=2>", 20) ^ "</body></html>"

      (* 7. Bug #12 O(N) huge-attribute & huge-comment stress under 16 MiB heap *)
      fun testBigAttrAndComment () =
        let
          val bigVal = BombHarness.repeatStr ("abcdefgh", 8192) (* 64 KiB *)
          val bigDocStr =
            "<!DOCTYPE html><html><body><!--" ^ bigVal ^ "--><div data-big=\"" ^ bigVal ^ "\">ok</div></body></html>"
          val bigDoc = Html.parse bigDocStr
          val serialized = Html.toString bigDoc
          val bigOk = String.isSubstring "data-big=" serialized andalso String.isSubstring "ok</div>" serialized

          val streamPayload =
            Byte.stringToBytes ("<!DOCTYPE html><html><body><!--" ^ BombHarness.repeatStr ("abcdefgh", 32768) ^ "--><div data-big=\"" ^ BombHarness.repeatStr ("abcdefgh", 32768) ^ "\">stream</div></body></html>")
          val sLen = Word8Vector.length streamPayload
          val posRef = ref 0
          fun feedChunk () =
            let val p = !posRef in
              if p >= sLen then NONE
              else
                let val n = Int.min (8192, sLen - p) in
                  posRef := p + n;
                  SOME (Word8VectorSlice.slice (streamPayload, p, SOME n))
                end
            end
          val r = HtmlStream.fromChunks HtmlConfig.default feedChunk
          val sawStreamText =
            HtmlStream.fold (fn (HtmlStream.Characters t, _, acc) => acc orelse t = "stream" | (_, _, acc) => acc) false r
        in
          bigOk andalso sawStreamText
        end
    in
      BombHarness.runSuite {
        suite = "html-bomb-bound",
        checks = [
          ("maxInputBytes", fn () => withLim baseLim (fn cfg => raisesLimit "maxInputBytes" (fn () => Html.parseWith cfg bigInput))),
          ("maxTokenBytes-attr", fn () => withLim tokLim (fn cfg => raisesLimit "maxTokenBytes-attr" (fn () => Html.parseWith cfg giantAttr))),
          ("maxTokenBytes-comment", fn () => withLim tokLim (fn cfg => raisesLimit "maxTokenBytes-comment" (fn () => Html.parseBytes cfg (Byte.stringToBytes giantComment)))),
          ("maxAttributes", fn () => withLim baseLim (fn cfg => raisesLimit "maxAttributes" (fn () => Html.parseWith cfg manyAttrs))),
          ("maxElementDepth", fn () => withLim baseLim (fn cfg => raisesLimit "maxElementDepth" (fn () => Html.parseWith cfg deepNested))),
          ("maxNodes", fn () => withLim baseLim (fn cfg => raisesLimit "maxNodes" (fn () => Html.parseWith cfg manyNodes))),
          ("maxErrors", fn () => raisesLimit "maxErrors" (fn () => Html.parseWith errCfg manyErrs)),
          ("O(N)-64KiB-DOM-and-512KiB-streamed-attr-comment", testBigAttrAndComment)
        ]
      }
    end
end

val () = HtmlBombBound.main ()
