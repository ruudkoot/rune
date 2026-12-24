(* Phoneme inventories, distinctive articulatory features, IPA/ARPAbet/X-SAMPA
   conversions, and Maximal-Onset syllabification.

   Area: Machine learning, NLP, and vision

   See also: `SPEECH_ERROR`, `SPEECH_G2P`, `SPEECH_TTS` *)
signature SPEECH_PHONEME =
sig
  (* Lexical stress level carried by a phoneme or syllable. *)
  datatype stress =
      Unstressed (* Unstressed or non-syllabic segment (`0`). *)
    | Primary    (* Primary lexical stress (`1`, IPA primary stress mark). *)
    | Secondary  (* Secondary lexical stress (`2`, IPA secondary stress mark). *)

  (* Broad manner of articulation for consonant and vowel classification. *)
  datatype manner =
      Vowel              (* Syllabic vocoid with unobstructed vocal tract. *)
    | Stop               (* Oral plosive with complete articulatory closure. *)
    | Nasal              (* Nasal stop with lowered velum. *)
    | Fricative          (* Turbulent constriction fricative. *)
    | Affricate          (* Stop release into homorganic fricative. *)
    | Approximant        (* Non-turbulent central approximant or glide. *)
    | LateralApproximant (* Lateral airflow approximant. *)
    | Tap                (* Single ballistic tongue tap or flap. *)
    | Trill              (* Repeated aerodynamic articulatory trill. *)
    | Silence            (* Pause or silence marker. *)

  (* Primary place of articulation or vowel frontness. *)
  datatype place =
      Bilabial | Labiodental | Dental | Alveolar | Postalveolar
    | Retroflex | Palatal | Velar | Uvular | Pharyngeal | Glottal
    | Front | Central | Back | UnknownPlace

  (* Vowel tongue height classification. *)
  datatype height =
      High | NearHigh | HighMid | Mid | LowMid | NearLow | Low | NotVowel

  (* Articulatory distinctive feature bundle for a phoneme. *)
  type features = {
    voiced : bool,
    sonorant : bool,
    consonantal : bool,
    syllabic : bool,
    continuant : bool,
    nasal : bool,
    strident : bool,
    rounded : bool,
    tense : bool,
    manner : manner,
    place : place,
    height : height
  }

  (* Canonical phoneme representation across IPA, ARPAbet, and X-SAMPA. *)
  type phoneme = {
    ipa : string,
    arpa : string option,
    xsampa : string,
    stress : stress,
    features : features
  }

  (* Syllabified group of phonemes partitioned into onset, nucleus, and coda. *)
  type syllable = {
    onset : phoneme list,
    nucleus : phoneme list,
    coda : phoneme list,
    stress : stress
  }

  (* `ipaInventory ()` returns the built-in inventory of supported phonemes in canonical order.

     Example: `List.length (SpeechPhoneme.ipaInventory ()) >= 50` *)
  val ipaInventory : unit -> phoneme list

  (* `lookupIpa sym` looks up a single IPA symbol `sym` (with optional stress or length marks).

     Example: `Option.isSome (SpeechPhoneme.lookupIpa "\195\166")` *)
  val lookupIpa : string -> phoneme option

  (* `lookupArpa sym` looks up a single ARPAbet symbol `sym` with optional stress digit `0`, `1`, or `2`.

     Example: `Option.map #ipa (SpeechPhoneme.lookupArpa "AE1") = SOME "\195\166"` *)
  val lookupArpa : string -> phoneme option

  (* `lookupXsampa sym` looks up a single X-SAMPA phoneme symbol `sym`.

     Example: `Option.map #ipa (SpeechPhoneme.lookupXsampa "S") = SOME "\202\131"` *)
  val lookupXsampa : string -> phoneme option

  (* `parseIpa s` parses an IPA transcription string into a list of phonemes.

     Recognizes primary (`U+02C8`) and secondary (`U+02CC`) stress marks and syllable breaks.

     Raises: `SpeechError.Error` with `Phoneme` on unrecognized IPA symbols.

     Example: `SpeechPhoneme.toArpaList (SpeechPhoneme.parseIpa "k\203\136\195\166t") = ["K", "AE1", "T"]` *)
  val parseIpa : string -> phoneme list

  (* `parseArpa syms` converts a list of ARPAbet tokens into phonemes.

     Raises: `SpeechError.Error` with `Phoneme` if any token is unknown.

     Example: `List.length (SpeechPhoneme.parseArpa ["K", "AE1", "T"]) = 3` *)
  val parseArpa : string list -> phoneme list

  (* `parseArpaString s` parses whitespace-separated ARPAbet tokens into phonemes.

     Raises: `SpeechError.Error` with `Phoneme` if any token is unknown.

     Example: `List.length (SpeechPhoneme.parseArpaString "K AE1 T") = 3` *)
  val parseArpaString : string -> phoneme list

  (* `parseXsampa s` parses an X-SAMPA string into phonemes.

     Raises: `SpeechError.Error` with `Phoneme` on unrecognized X-SAMPA symbols.

     Example: `SpeechPhoneme.toArpaList (SpeechPhoneme.parseXsampa "k\"{t") = ["K", "AE1", "T"]` *)
  val parseXsampa : string -> phoneme list

  (* `toIpaString ps` renders phoneme sequence `ps` as a UTF-8 IPA string with stress marks.

     Example: `SpeechPhoneme.toIpaString (SpeechPhoneme.parseArpa ["K", "AE1", "T"]) = "k\203\136\195\166t"` *)
  val toIpaString : phoneme list -> string

  (* `toArpaList ps` converts phonemes `ps` into ARPAbet symbol strings with stress digits on vowels.

     Raises: `SpeechError.Error` with `Phoneme` if a phoneme has no ARPAbet mapping.

     Example: `SpeechPhoneme.toArpaList (SpeechPhoneme.parseIpa "k\203\136\195\166t") = ["K", "AE1", "T"]` *)
  val toArpaList : phoneme list -> string list

  (* `toArpaString ps` formats phonemes `ps` as space-separated ARPAbet symbols.

     Raises: `SpeechError.Error` with `Phoneme` if a phoneme has no ARPAbet mapping.

     Example: `SpeechPhoneme.toArpaString (SpeechPhoneme.parseIpa "k\203\136\195\166t") = "K AE1 T"` *)
  val toArpaString : phoneme list -> string

  (* `toXsampaString ps` formats phonemes `ps` as an X-SAMPA string with stress markers.

     Example: `SpeechPhoneme.toXsampaString (SpeechPhoneme.parseArpa ["K", "AE1", "T"]) = "k\"{t"` *)
  val toXsampaString : phoneme list -> string

  (* `ipaToArpa s` converts an IPA string directly to ARPAbet symbols.

     Raises: `SpeechError.Error` with `Phoneme` on unknown IPA or unmapped phonemes.

     Example: `SpeechPhoneme.ipaToArpa "k\203\136\195\166t" = ["K", "AE1", "T"]` *)
  val ipaToArpa : string -> string list

  (* `arpaToIpa syms` converts ARPAbet symbol strings directly to an IPA string.

     Raises: `SpeechError.Error` with `Phoneme` if any ARPAbet symbol is unknown.

     Example: `SpeechPhoneme.arpaToIpa ["K", "AE1", "T"] = "k\203\136\195\166t"` *)
  val arpaToIpa : string list -> string

  (* `ipaToXsampa s` converts an IPA string directly to X-SAMPA.

     Raises: `SpeechError.Error` with `Phoneme` on unknown IPA symbols.

     Example: `SpeechPhoneme.ipaToXsampa "k\203\136\195\166t" = "k\"{t"` *)
  val ipaToXsampa : string -> string

  (* `xsampaToIpa s` converts an X-SAMPA string directly to IPA.

     Raises: `SpeechError.Error` with `Phoneme` on unknown X-SAMPA symbols.

     Example: `SpeechPhoneme.xsampaToIpa "k\"{t" = "k\203\136\195\166t"` *)
  val xsampaToIpa : string -> string

  (* `arpaToXsampa syms` converts ARPAbet symbols directly to X-SAMPA.

     Raises: `SpeechError.Error` with `Phoneme` if any ARPAbet symbol is unknown.

     Example: `SpeechPhoneme.arpaToXsampa ["K", "AE1", "T"] = "k\"{t"` *)
  val arpaToXsampa : string list -> string

  (* `xsampaToArpa s` converts an X-SAMPA string directly to ARPAbet symbols.

     Raises: `SpeechError.Error` with `Phoneme` on unknown X-SAMPA or unmapped phonemes.

     Example: `SpeechPhoneme.xsampaToArpa "k\"{t" = ["K", "AE1", "T"]` *)
  val xsampaToArpa : string -> string list

  (* `featureVector p` returns a fixed-length articulatory feature vector in `[0.0, 1.0]`.

     Example: `Vector.length (SpeechPhoneme.featureVector (valOf (SpeechPhoneme.lookupIpa "p"))) = 18` *)
  val featureVector : phoneme -> real vector

  (* `phonemeDistance (a, b)` computes normalized Manhattan articulatory distance in `[0.0, 1.0]`.

     Example: `SpeechPhoneme.phonemeDistance (valOf (SpeechPhoneme.lookupIpa "p"), valOf (SpeechPhoneme.lookupIpa "b")) < SpeechPhoneme.phonemeDistance (valOf (SpeechPhoneme.lookupIpa "p"), valOf (SpeechPhoneme.lookupIpa "i"))` *)
  val phonemeDistance : phoneme * phoneme -> real

  (* `sonority p` returns the integer sonority rank of `p` (`0` for silence, `1..7` otherwise).

     Example: `SpeechPhoneme.sonority (valOf (SpeechPhoneme.lookupIpa "a")) > SpeechPhoneme.sonority (valOf (SpeechPhoneme.lookupIpa "p"))` *)
  val sonority : phoneme -> int

  (* `syllabify ps` groups phonemes `ps` into syllables via the Maximal Onset Principle.

     Example: `List.length (SpeechPhoneme.syllabify (SpeechPhoneme.parseArpa ["K", "AE1", "T"])) = 1` *)
  val syllabify : phoneme list -> syllable list

  (* `formatSyllables syls` renders syllables as dot-separated IPA with syllable-initial stress.

     Example: `SpeechPhoneme.formatSyllables (SpeechPhoneme.syllabify (SpeechPhoneme.parseArpa ["B", "AH0", "T", "ER0"])) = "b\201\153.t\201\154"` *)
  val formatSyllables : syllable list -> string
end
