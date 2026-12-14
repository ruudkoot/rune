(* Standalone RuneOnly example: UTS #46 vs IDNA2008 vs WHATWG URL conversion,
   detailed error diagnostics, Punycode inspect, and UTS #39 homograph defense. *)
structure DomainCheckAndConvert =
struct
  fun showDomain (label : string, dom : string) =
    let
      val r46 = Idna.toAsciiResult Idna.uts46 dom
      val r08 = Idna.toAsciiResult Idna.idna2008Register dom
      val whatwg = Idna.domainToAscii {beStrict = false} dom
      val disp = IdnaSecurity.safeDisplayDefault dom
      val report = IdnaSecurity.assess IdnaSecurity.defaultPolicy dom
    in
      print ("=== " ^ label ^ " ===\n");
      print ("  UTS #46 ASCII : " ^ #ascii r46 ^
             (if null (#errors r46) then " (valid)\n"
              else " (errors: " ^ String.concatWith ", " (List.map Idna.formatError (#errors r46)) ^ ")\n"));
      print ("  IDNA2008 Reg  : " ^
             (if null (#errors r08) then #ascii r08 ^ " (valid)\n"
              else "rejected (" ^ String.concatWith ", " (List.map (Idna.errorCodeTag o #code) (#errors r08)) ^ ")\n"));
      print ("  WHATWG lenient: " ^ (case whatwg of SOME a => a | NONE => "<failure>") ^ "\n");
      print ("  Safe display  : " ^ disp ^
             (if #isBidiDomain report then " [bidi]" else "") ^ "\n")
    end

  fun main () =
    let
      val german = "B\195\188cher.de"
      val sharpS = "Fa\195\159.de"
      val coffee = "\226\152\149.us"
      val cyrSpoof = "p\208\176ypal.com"
      val puny = Punycode.encode "b\195\188cher"
    in
      print ("IDNA Unicode version: " ^ Idna.version ^ "\n");
      print ("Punycode(\"buecher\"): " ^ puny ^ " -> " ^ Punycode.decode puny ^ "\n");
      showDomain ("German umlaut", german);
      showDomain ("German sharp s (deviation)", sharpS);
      showDomain ("Emoji coffee (NV8)", coffee);
      showDomain ("Cyrillic homograph spoof", cyrSpoof);
      print ("Confusable with paypal.com: "
             ^ Bool.toString (IdnaSecurity.isConfusableDomain ("paypal.com", cyrSpoof)) ^ "\n")
    end
end

val () = DomainCheckAndConvert.main ()
