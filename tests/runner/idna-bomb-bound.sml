(* M9 capped-heap bomb-resistance proof: verifies all 14 adversarial IDNA and
   Punycode bomb classes are cleanly rejected inside a hard 16 MiB VM heap cap
   (--heap-size 16777216 --heap-limit 16777216) without OOM or quadratic blowup:
     1. CVE-2024-3651 quadratic Punycode insertion bomb (giant xn-- label)
     2. 32-bit Punycode delta / varint overflow bomb (xn--999999999999999)
     3. Repeated U+FDFA (18x NFKC/UTS #46 expansion) amplification bomb
     4. 100k combining-mark NFC sorting flood
     5. 100k-label dot flood (a.a.a.a...)
     6. 1 MiB single non-ASCII label bomb
     7. Double/fake A-label (xn--xn--..., xn--, xn---, xn--abc-)
     8. Punycode dot-injection & non-ASCII in xn-- label (xn--a-ecp, xn--a-<U+00E4>)
     9. Malformed / overlong / truncated UTF-8 byte attacks
    10. Punycode non-scalar decoded code point (> 0x10FFFF / surrogate)
    11. Trojan Source explicit bidi controls (RLO U+202E, isolates U+2066..2069)
    12. Invisible ZWJ / ZWNJ spoofing outside CONTEXTJ (a<ZWJ>b.com)
    13. DNS length ceiling violations (64-byte label & 254-byte domain)
    14. Cyrillic/Greek homograph & mixed-number spoofs blocked by IdnaSecurity *)
structure IdnaBombBound =
struct
  fun repeatStr (s : string, n : int) : string =
    String.concat (List.tabulate (n, fn _ => s))

  fun hasErrCode (want : Idna.error_code) (r : {ascii : string, errors : Idna.error list}) : bool =
    List.exists (fn e => #code e = want) (#errors r)

  fun punyFails (want : Punycode.error_kind) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle Punycode.PunycodeError (k, _) => k = want

  fun main () =
    let
      (* 1. CVE-2024-3651 quadratic Punycode insertion bomb *)
      val quadPuny = repeatStr ("a", 4000)
      val b1 =
        punyFails Punycode.OutputLimitExceeded (fn () => Punycode.decodeWithLimit 256 quadPuny)
        andalso hasErrCode Idna.InputTooLong (Idna.toAsciiResult Idna.default ("xn--" ^ repeatStr ("a", 5000)))
        andalso hasErrCode Idna.PunycodeInvalid (Idna.toAsciiResult Idna.default ("xn--" ^ repeatStr ("a", 1500)))

      (* 2. 32-bit Punycode integer overflow *)
      val b2 =
        punyFails Punycode.Overflow (fn () => Punycode.decode "999999999999999")
        andalso hasErrCode Idna.PunycodeInvalid (Idna.toAsciiResult Idna.default "xn--999999999999999.com")

      (* 3. Repeated U+FDFA (expands 1 -> 18 chars under UTS #46 mapping) *)
      val fdfa = Utf8.encode 0xFDFA
      val fdfaBomb = repeatStr (fdfa, 2000) (* 6000 bytes -> rejected by maxInputBytes *)
      val fdfaWithinCap = repeatStr (fdfa, 200) (* 600 bytes -> expands to 3600 chars -> disallowed spaces / too long *)
      val b3 =
        hasErrCode Idna.InputTooLong (Idna.toAsciiResult Idna.default fdfaBomb)
        andalso not (Idna.isValid fdfaWithinCap)

      (* 4. 100k combining marks NFC flood *)
      val markBomb = "a" ^ repeatStr ("\204\129", 50000)
      val b4 = hasErrCode Idna.InputTooLong (Idna.toAsciiResult Idna.default markBomb)

      (* 5. 100k-label dot flood *)
      val labelFlood = repeatStr ("a.", 50000) ^ "a"
      val b5 = hasErrCode Idna.InputTooLong (Idna.toAsciiResult Idna.default labelFlood)

      (* 6. 1 MiB single non-ASCII label *)
      val giantLabel = repeatStr ("\195\169", 524288)
      val b6 = hasErrCode Idna.InputTooLong (Idna.toAsciiResult Idna.default giantLabel)

      (* 7. Fake / empty / all-ASCII / double A-labels *)
      val b7 =
        hasErrCode Idna.PunycodeEmptyOrAscii (Idna.toAsciiResult Idna.default "xn--")
        andalso hasErrCode Idna.PunycodeInvalid (Idna.toAsciiResult Idna.default "xn---")
        andalso hasErrCode Idna.PunycodeEmptyOrAscii (Idna.toAsciiResult Idna.default "xn--abc-")
        andalso hasErrCode Idna.HyphenIn3And4 (Idna.toAsciiResult Idna.default "xn--xn--a--gua.pt")

      (* 8. Punycode dot-injection & non-ASCII in xn-- label *)
      val b8 =
        hasErrCode Idna.DisallowedCodePoint (Idna.toAsciiResult Idna.default "xn--a-ecp.ru")
        andalso hasErrCode Idna.PunycodeInvalid (Idna.toAsciiResult Idna.default "xn--a-\195\164.pt")

      (* 9. Malformed / overlong / truncated UTF-8 *)
      val b9 =
        hasErrCode Idna.InvalidUtf8 (Idna.toAsciiResult Idna.default "a\255b.com")
        andalso hasErrCode Idna.InvalidUtf8 (Idna.toAsciiResult Idna.default "\192\128.com")
        andalso hasErrCode Idna.InvalidUtf8 (Idna.toAsciiResult Idna.default "\224\128.com")

      (* 10. Punycode non-scalar decoded code point *)
      val b10 =
        punyFails Punycode.NonScalarCodePoint (fn () => Punycode.decode "00000a")
        andalso hasErrCode Idna.PunycodeInvalid (Idna.toAsciiResult Idna.default "xn--00000a.com")

      (* 11. Trojan Source explicit bidi controls (RLO U+202E, RLI U+2067, PDI U+2069) *)
      val b11 =
        hasErrCode Idna.DisallowedCodePoint (Idna.toAsciiResult Idna.default ("a" ^ Utf8.encode 0x202E ^ "b.com"))
        andalso hasErrCode Idna.DisallowedCodePoint (Idna.toAsciiResult Idna.default ("a" ^ Utf8.encode 0x2067 ^ "b.com"))
        andalso hasErrCode Idna.DisallowedCodePoint (Idna.toAsciiResult Idna.default ("a" ^ Utf8.encode 0x2069 ^ "b.com"))

      (* 12. Invisible ZWJ / ZWNJ spoofing outside CONTEXTJ *)
      val b12 =
        hasErrCode Idna.ContextJInvalidZwnj (Idna.toAsciiResult Idna.default ("a" ^ Utf8.encode 0x200C ^ "b.com"))
        andalso hasErrCode Idna.ContextJInvalidZwj (Idna.toAsciiResult Idna.default ("a" ^ Utf8.encode 0x200D ^ "b.com"))

      (* 13. DNS length ceilings: 64-byte label and 254-byte domain *)
      val lbl64 = repeatStr ("a", 64) ^ ".com"
      val dom254 = repeatStr ("a", 63) ^ "." ^ repeatStr ("b", 63) ^ "."
                   ^ repeatStr ("c", 63) ^ "." ^ repeatStr ("d", 62) (* 63*3 + 62 + 3 = 254 *)
      val b13 =
        hasErrCode Idna.LabelTooLong (Idna.toAsciiResult Idna.default lbl64)
        andalso hasErrCode Idna.DomainTooLong (Idna.toAsciiResult Idna.default dom254)

      (* 14. Cyrillic/Greek homograph & mixed-number spoofs blocked by IdnaSecurity *)
      val cyrSpoof = "p\208\176ypal.com"
      val mixedNum = "bank1\224\165\168.com" (* Latin '1' + Devanagari '2' U+0968 *)
      val bidiMixedNum = "bank1\217\162.com" (* Latin + Arabic-Indic '2' U+0662 -> Bidi error *)
      val b14 =
        IdnaSecurity.safeDisplayDefault cyrSpoof = Idna.toAscii cyrSpoof
        andalso IdnaSecurity.isConfusableDomain ("paypal.com", cyrSpoof)
        andalso IdnaSecurity.safeDisplayDefault mixedNum = Idna.toAscii mixedNum
        andalso not (Idna.isValid bidiMixedNum)

      val results = [
        ("1-quadratic-punycode", b1),
        ("2-punycode-overflow", b2),
        ("3-fdfa-expansion", b3),
        ("4-combining-mark-flood", b4),
        ("5-label-flood", b5),
        ("6-giant-label", b6),
        ("7-fake-alabel", b7),
        ("8-dot-injection", b8),
        ("9-invalid-utf8", b9),
        ("10-non-scalar-punycode", b10),
        ("11-trojan-source-bidi", b11),
        ("12-invisible-joiners", b12),
        ("13-dns-length-ceilings", b13),
        ("14-homograph-and-mixed-numbers", b14)
      ]
      val failed = List.filter (fn (_, ok) => not ok) results
    in
      case failed of
        [] => print ("PASS idna bomb-bound: all " ^ Int.toString (length results) ^ " bomb classes rejected inside 16 MiB heap\n")
      | fs =>
          (print ("FAIL idna bomb-bound: " ^ String.concatWith ", " (List.map #1 fs) ^ "\n");
           OS.Process.exit OS.Process.failure)
    end
end

val () = IdnaBombBound.main ()
