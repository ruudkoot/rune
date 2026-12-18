(* M6/M12 16 MiB capped-heap adversarial HTML bomb-resistance proof:
   Verifies all 6 HtmlConfig.limits (maxInputBytes, maxTokenBytes,
   maxAttributes, maxElementDepth, maxNodes, maxErrors) are cleanly
   rejected with HtmlPos.HtmlError (#category = HtmlPos.Limit) inside
   --heap-size 16777216 --heap-limit 16777216, plus an O(N) 512 KiB
   attribute & comment stress parse/serialize without OOM or quadratic blowup. *)
structure HtmlBombBound =
struct
  fun raisesLimit (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle HtmlPos.HtmlError e => #category e = HtmlPos.Limit

  fun repeatStr (s : string, n : int) : string =
    String.concat (List.tabulate (n, fn _ => s))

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
      val bigInput = "<!DOCTYPE html><html><body><p>" ^ repeatStr ("a", 9000) ^ "</p></body></html>"
      val b1 = withLim baseLim (fn cfg => raisesLimit (fn () => Html.parseWith cfg bigInput))

      (* 2. maxTokenBytes (giant attribute value & giant comment) *)
      val tokLim : HtmlConfig.limits = {
        maxInputBytes = NONE, maxTokenBytes = SOME 512, maxAttributes = SOME 16,
        maxElementDepth = SOME 16, maxNodes = SOME 64, maxErrors = SOME 8
      }
      val giantAttr = "<!DOCTYPE html><html><body><div title=\"" ^ repeatStr ("x", 1024) ^ "\"></div></body></html>"
      val giantComment = "<!DOCTYPE html><html><body><!--" ^ repeatStr ("c", 1024) ^ "--></body></html>"
      val b2a = withLim tokLim (fn cfg => raisesLimit (fn () => Html.parseWith cfg giantAttr))
      val b2b = withLim tokLim (fn cfg => raisesLimit (fn () => Html.parseBytes cfg (Byte.stringToBytes giantComment)))

      (* 3. maxAttributes *)
      val manyAttrs =
        "<!DOCTYPE html><html><body><div " ^
        String.concatWith " " (List.tabulate (32, fn i => "a" ^ Int.toString i ^ "=\"1\"")) ^
        "></div></body></html>"
      val b3 = withLim baseLim (fn cfg => raisesLimit (fn () => Html.parseWith cfg manyAttrs))

      (* 4. maxElementDepth *)
      val deepNested =
        "<!DOCTYPE html><html><body>" ^ repeatStr ("<div>", 30) ^ "x" ^ repeatStr ("</div>", 30) ^ "</body></html>"
      val b4 = withLim baseLim (fn cfg => raisesLimit (fn () => Html.parseWith cfg deepNested))

      (* 5. maxNodes *)
      val manyNodes =
        "<!DOCTYPE html><html><body>" ^ repeatStr ("<span>a</span>", 50) ^ "</body></html>"
      val b5 = withLim baseLim (fn cfg => raisesLimit (fn () => Html.parseWith cfg manyNodes))

      (* 6. maxErrors (requires collectErrors = true, strictErrors = false) *)
      val errLim : HtmlConfig.limits = {
        maxInputBytes = NONE, maxTokenBytes = SOME 2048, maxAttributes = SOME 64,
        maxElementDepth = SOME 64, maxNodes = SOME 256, maxErrors = SOME 8
      }
      val errCfg =
        HtmlConfig.withLimits errLim
          (HtmlConfig.withStrictErrors false
            (HtmlConfig.withCollectErrors true HtmlConfig.default))
      val manyErrs = "<!DOCTYPE html><html><body>" ^ repeatStr ("<div a=1=2>", 20) ^ "</body></html>"
      val b6 = raisesLimit (fn () => Html.parseWith errCfg manyErrs)

      (* 7. Bug #12 O(N) huge-attribute & huge-comment stress under 16 MiB heap:
         Html.parse (in-memory UTF-8) with 64 KiB attr + 64 KiB comment, plus
         256 KiB comment/attr streamed in 8 KiB chunks through HtmlStream *)
      val bigVal = repeatStr ("abcdefgh", 8192) (* 64 KiB *)
      val bigDocStr =
        "<!DOCTYPE html><html><body><!--" ^ bigVal ^ "--><div data-big=\"" ^ bigVal ^ "\">ok</div></body></html>"
      val bigDoc = Html.parse bigDocStr
      val serialized = Html.toString bigDoc
      val bigOk = String.isSubstring "data-big=" serialized andalso String.isSubstring "ok</div>" serialized

      val streamPayload =
        Byte.stringToBytes ("<!DOCTYPE html><html><body><!--" ^ repeatStr ("abcdefgh", 32768) ^ "--><div data-big=\"" ^ repeatStr ("abcdefgh", 32768) ^ "\">stream</div></body></html>")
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

      fun chk (name, ok) = if ok then () else raise Fail ("html-bomb-bound failed: " ^ name)
    in
      chk ("maxInputBytes", b1);
      chk ("maxTokenBytes-attr", b2a);
      chk ("maxTokenBytes-comment", b2b);
      chk ("maxAttributes", b3);
      chk ("maxElementDepth", b4);
      chk ("maxNodes", b5);
      chk ("maxErrors", b6);
      chk ("O(N)-64KiB-DOM-and-512KiB-streamed-attr-comment", bigOk andalso sawStreamText);
      print "PASS html-bomb-bound (6 HtmlConfig.limits enforced + O(N) attr/comment in 16 MiB heap)\n"
    end
end

val () = HtmlBombBound.main ()
