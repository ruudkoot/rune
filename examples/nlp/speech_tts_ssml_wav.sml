(* Standalone Rune-only example: W3C SSML 1.1 Parsing, G2P -> IPA,
   Klatt Formant & TD-PSOLA Synthesis, and WAV Encode/Round-Trip Verification. *)
structure SpeechTtsSsmlWavExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("speech_tts_ssml_wav failed: " ^ msg)

  fun fmt2 (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 2)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 2)) x

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun main () : unit =
    let
      val () = print "nlp/speech_tts_ssml_wav:\n"

      (* 1. Parse W3C SSML 1.1 markup *)
      val ssmlXml =
        "<speak version=\"1.1\" xml:lang=\"en-US\">" ^
        "<s><emphasis level=\"strong\">Hello</emphasis>, " ^
        "<sub alias=\"Standard ML\">SML</sub>!</s>" ^
        "<break time=\"180ms\"/>" ^
        "<prosody rate=\"1.05\" pitch=\"+2st\">" ^
        "It costs <say-as interpret-as=\"cardinal\">42</say-as> units. " ^
        "<phoneme alphabet=\"ipa\" ph=\"k\203\136\195\166t\">cat</phoneme>." ^
        "</prosody>" ^
        "</speak>"
      val ssmlDoc = SpeechSsml.parse ssmlXml
      val plainText = SpeechSsml.toPlainText ssmlDoc
      val flatSegs = SpeechSsml.flatten ssmlDoc
      val () = need (String.isSubstring "Standard ML" plainText, "SSML <sub> alias missing")
      val () = need (List.length flatSegs >= 3, "SSML flatten produced too few segments")

      (* 2. G2P normalization, CMUdict lookup, NRL LTS rules & IPA/ARPAbet/X-SAMPA *)
      val lex = SpeechG2p.defaultLexicon ()
      val normSpoken = SpeechG2p.normalizeSpoken "Dr. Lee paid $12.50 at 9:05."
      val knightPs = SpeechG2p.wordToPhonemes lex "knight"
      val knightIpa = SpeechPhoneme.toIpaString knightPs
      val knightArpa = SpeechPhoneme.toArpaString knightPs
      val knightXs = SpeechPhoneme.toXsampaString knightPs
      val syls = SpeechPhoneme.syllabify (SpeechPhoneme.parseArpa ["B", "AH0", "T", "ER0"])
      val () = need (String.isSubstring "doctor Lee paid twelve dollars" normSpoken,
                     "Spoken normalization mismatch: " ^ normSpoken)
      val () = need (knightArpa = "N AY1 T", "Expected knight -> N AY1 T, got " ^ knightArpa)
      val () = need (List.length syls = 2, "Expected 2 syllables for 'butter'")

      (* 3. Klatt (1980) formant synthesis & TD-PSOLA diphone synthesis *)
      val voice = SpeechTts.defaultVoice
      val klattAudio = SpeechTts.synthesizeSsml voice ssmlDoc
      val psolaAudio = SpeechTts.synthesizePsolaDiphones
        (SpeechTts.defaultDiphoneBank ()) voice
        (SpeechG2p.wordToPhonemes lex "hello")
      val () = need (Audio.frameCount klattAudio > 8000 andalso Audio.sampleRate klattAudio = 16000,
                     "Klatt SSML audio invalid")
      val () = need (Audio.frameCount psolaAudio > 1000 andalso Audio.sampleRate psolaAudio = 16000,
                     "TD-PSOLA audio invalid")

      (* 4. Encode WAV via lib/wav, write to temp dir, inspectHeader & round-trip decode *)
      val wavBytes = Wav.encode klattAudio
      val (hdrFrames, rtFrames, peakDb) =
        withTempDir (fn dir =>
          let
            val wavPath = OS.Path.concat (dir, "tts_ssml.wav")
            val () = Wav.writeFile wavPath klattAudio
            val rawRead =
              let
                val ins = BinIO.openIn wavPath
                val bytes = (BinIO.inputAll ins) handle ex => (BinIO.closeIn ins; raise ex)
                val () = BinIO.closeIn ins
              in
                bytes
              end
            val hdr = Wav.inspectHeader rawRead
            val decoded = Wav.decodeFile wavPath
            val () = need (#sampleRate hdr = 16000 andalso #channels hdr = 1,
                           "WAV header mismatch")
            val () = need (Audio.frameCount decoded = Audio.frameCount klattAudio,
                           "WAV decoded frameCount mismatch")
            val () = need (Audio.sampleRate decoded = 16000, "WAV decoded sampleRate mismatch")
          in
            (IntInf.toInt (#frameCount hdr), Audio.frameCount decoded, Audio.peakDbfs decoded)
          end)
      val () = need (hdrFrames = rtFrames andalso peakDb > ~60.0 andalso peakDb <= 0.1,
                     "WAV peak/frame sanity check failed")
    in
      print ("  SSML & G2P: plain=\"" ^ plainText ^ "\", knight IPA=" ^ knightIpa
             ^ " / ARPA=" ^ knightArpa ^ " / X-SAMPA=" ^ knightXs ^ "\n");
      print ("  TTS & WAV: klattFrames=" ^ Int.toString rtFrames
             ^ ", psolaFrames=" ^ Int.toString (Audio.frameCount psolaAudio)
             ^ ", wavBytes=" ^ Int.toString (Word8Vector.length wavBytes)
             ^ ", peak=" ^ fmt2 peakDb ^ " dBFS\n");
      print "PASS nlp/speech_tts_ssml_wav\n"
    end
end

val () = SpeechTtsSsmlWavExample.main ()
