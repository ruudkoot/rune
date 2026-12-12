(* Standalone RuneOnly example: RFC 3987 IRI parsing, structured Uri.authority
   inspection, IDNA-aware DNS ASCII URI conversion, and UTS #39 safe display. *)
structure IriHostPipeline =
struct
  fun showHost h =
    case h of
      Uri.RegName s => "RegName(" ^ s ^ ")"
    | Uri.IPv4 s => "IPv4(" ^ s ^ ")"
    | Uri.IPv6 s => "IPv6(" ^ s ^ ")"
    | Uri.IPvFuture s => "IPvFuture(" ^ s ^ ")"

  fun inspectIri raw =
    let
      val iri = Uri.parse (Uri.Rfc3987, raw)
      val ascii = Uri.iriToAsciiUri iri
      val display = Uri.uriToDisplayIri ascii
    in
      print ("Input   : " ^ raw ^ "\n");
      (case Uri.authority iri of
         NONE => print "Auth    : <none>\n"
       | SOME {userinfo, host, port} =>
           print ("Auth    : host=" ^ showHost host
                  ^ (case userinfo of SOME u => " user=" ^ u | NONE => "")
                  ^ (case port of SOME p => " port=" ^ Int.toString p | NONE => "") ^ "\n"));
      print ("ASCII   : " ^ Uri.toString ascii ^ "\n");
      print ("Display : " ^ Uri.toString display ^ "\n\n")
    end

  fun main () =
    (inspectIri "https://B\195\188cher.de:8443/caf\195\169?q=1#top";
     inspectIri "https://\230\151\165\230\156\172\232\170\158.jp/index.html";
     inspectIri "https://p\208\176ypal.com/login";
     inspectIri "https://[2001:DB8::1]:443/status";
     print ("Canonical host match: "
            ^ Bool.toString (Idna.equalDomain ("B\195\188cher.de", Uri.normalizeHost "xn--bcher-kva.DE")) ^ "\n"))
end

val () = IriHostPipeline.main ()
