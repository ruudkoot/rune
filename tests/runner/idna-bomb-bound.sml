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
  fun hasErrCode (want : Idna.error_code) (r : {ascii : string, errors : Idna.error list}) : bool =
    List.exists (fn e => #code e = want) (#errors r)

  fun punyFails (name : string) (want : Punycode.error_kind) (f : unit -> 'a) : bool =
    BombHarness.expectReject {
      name = name,
      run = f,
      isExpected = fn Punycode.PunycodeError (k, _) => k = want | _ => false
    }

  fun main () =
    let
      val quadPuny = BombHarness.repeatStr ("a", 4000)
      val fdfa = Utf8.encode 0xFDFA
      val fdfaBomb = BombHarness.repeatStr (fdfa, 2000)
      val fdfaWithinCap = BombHarness.repeatStr (fdfa, 200)
      val markBomb = "a" ^ BombHarness.repeatStr ("\204\129", 50000)
      val labelFlood = BombHarness.repeatStr ("a.", 50000) ^ "a"
      val giantLabel = BombHarness.repeatStr ("\195\169", 524288)
      val lbl64 = BombHarness.repeatStr ("a", 64) ^ ".com"
      val dom254 =
        BombHarness.repeatStr ("a", 63) ^ "." ^ BombHarness.repeatStr ("b", 63) ^ "."
        ^ BombHarness.repeatStr ("c", 63) ^ "." ^ BombHarness.repeatStr ("d", 62)
      val cyrSpoof = "p\208\176ypal.com"
      val mixedNum = "bank1\224\165\168.com"
      val bidiMixedNum = "bank1\217\162.com"
    in
      BombHarness.runSuite {
        suite = "idna-bomb-bound",
        checks = [
          ("1-quadratic-punycode", fn () =>
            punyFails "puny-limit" Punycode.OutputLimitExceeded (fn () => Punycode.decodeWithLimit 256 quadPuny)
            andalso hasErrCode Idna.InputTooLong (Idna.toAsciiResult Idna.default ("xn--" ^ BombHarness.repeatStr ("a", 5000)))
            andalso hasErrCode Idna.PunycodeInvalid (Idna.toAsciiResult Idna.default ("xn--" ^ BombHarness.repeatStr ("a", 1500)))),
          ("2-punycode-overflow", fn () =>
            punyFails "puny-overflow" Punycode.Overflow (fn () => Punycode.decode "999999999999999")
            andalso hasErrCode Idna.PunycodeInvalid (Idna.toAsciiResult Idna.default "xn--999999999999999.com")),
          ("3-fdfa-expansion", fn () =>
            hasErrCode Idna.InputTooLong (Idna.toAsciiResult Idna.default fdfaBomb)
            andalso not (Idna.isValid fdfaWithinCap)),
          ("4-combining-mark-flood", fn () =>
            hasErrCode Idna.InputTooLong (Idna.toAsciiResult Idna.default markBomb)),
          ("5-label-flood", fn () =>
            hasErrCode Idna.InputTooLong (Idna.toAsciiResult Idna.default labelFlood)),
          ("6-giant-label", fn () =>
            hasErrCode Idna.InputTooLong (Idna.toAsciiResult Idna.default giantLabel)),
          ("7-fake-alabel", fn () =>
            hasErrCode Idna.PunycodeEmptyOrAscii (Idna.toAsciiResult Idna.default "xn--")
            andalso hasErrCode Idna.PunycodeInvalid (Idna.toAsciiResult Idna.default "xn---")
            andalso hasErrCode Idna.PunycodeEmptyOrAscii (Idna.toAsciiResult Idna.default "xn--abc-")
            andalso hasErrCode Idna.HyphenIn3And4 (Idna.toAsciiResult Idna.default "xn--xn--a--gua.pt")),
          ("8-dot-injection", fn () =>
            hasErrCode Idna.DisallowedCodePoint (Idna.toAsciiResult Idna.default "xn--a-ecp.ru")
            andalso hasErrCode Idna.PunycodeInvalid (Idna.toAsciiResult Idna.default "xn--a-\195\164.pt")),
          ("9-invalid-utf8", fn () =>
            hasErrCode Idna.InvalidUtf8 (Idna.toAsciiResult Idna.default "a\255b.com")
            andalso hasErrCode Idna.InvalidUtf8 (Idna.toAsciiResult Idna.default "\192\128.com")
            andalso hasErrCode Idna.InvalidUtf8 (Idna.toAsciiResult Idna.default "\224\128.com")),
          ("10-non-scalar-punycode", fn () =>
            punyFails "puny-nonscalar" Punycode.NonScalarCodePoint (fn () => Punycode.decode "00000a")
            andalso hasErrCode Idna.PunycodeInvalid (Idna.toAsciiResult Idna.default "xn--00000a.com")),
          ("11-trojan-source-bidi", fn () =>
            hasErrCode Idna.DisallowedCodePoint (Idna.toAsciiResult Idna.default ("a" ^ Utf8.encode 0x202E ^ "b.com"))
            andalso hasErrCode Idna.DisallowedCodePoint (Idna.toAsciiResult Idna.default ("a" ^ Utf8.encode 0x2067 ^ "b.com"))
            andalso hasErrCode Idna.DisallowedCodePoint (Idna.toAsciiResult Idna.default ("a" ^ Utf8.encode 0x2069 ^ "b.com"))),
          ("12-invisible-joiners", fn () =>
            hasErrCode Idna.ContextJInvalidZwnj (Idna.toAsciiResult Idna.default ("a" ^ Utf8.encode 0x200C ^ "b.com"))
            andalso hasErrCode Idna.ContextJInvalidZwj (Idna.toAsciiResult Idna.default ("a" ^ Utf8.encode 0x200D ^ "b.com"))),
          ("13-dns-length-ceilings", fn () =>
            hasErrCode Idna.LabelTooLong (Idna.toAsciiResult Idna.default lbl64)
            andalso hasErrCode Idna.DomainTooLong (Idna.toAsciiResult Idna.default dom254)),
          ("14-homograph-and-mixed-numbers", fn () =>
            IdnaSecurity.safeDisplayDefault cyrSpoof = Idna.toAscii cyrSpoof
            andalso IdnaSecurity.isConfusableDomain ("paypal.com", cyrSpoof)
            andalso IdnaSecurity.safeDisplayDefault mixedNum = Idna.toAscii mixedNum
            andalso not (Idna.isValid bidiMixedNum))
        ]
      }
    end
end

val () = IdnaBombBound.main ()
