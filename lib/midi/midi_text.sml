(* Lossless midicsv, JSON, MMA MIDI-XML, and Pretty score dump codecs
   (docs/plans/lib/midi.md, M8).

   Implements: MIDI_TEXT *)
structure MidiText :> MIDI_TEXT =
struct
  structure M = MidiMsg
  structure S = MidiSmf
  structure J = Json

  (* ---- John Walker midicsv 1.1 Exact Format ---- *)

  fun csvQuoteText (raw : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length raw
      fun oct3 b =
        let val d2 = b div 64 val d1 = (b div 8) mod 8 val d0 = b mod 8
        in "\\" ^ Int.toString d2 ^ Int.toString d1 ^ Int.toString d0 end
      fun lp (i, acc) =
        if i >= n then "\"" ^ String.concat (List.rev acc) ^ "\""
        else
          let val b = Word8.toInt (Word8Vector.sub (raw, i))
          in
            if b = 0x22 then lp (i + 1, "\"\"" :: acc)
            else if b = 0x5C then lp (i + 1, "\\\\" :: acc)
            else if b >= 0x20 andalso b <= 0x7E then lp (i + 1, String.str (Char.chr b) :: acc)
            else lp (i + 1, oct3 b :: acc)
          end
    in lp (0, []) end

  fun csvUnquoteText (s0 : string) : Word8Vector.vector =
    let
      val s = Ascii.trim s0
      val inner =
        if String.size s >= 2 andalso String.sub (s, 0) = #"\"" andalso String.sub (s, String.size s - 1) = #"\"" then
          String.substring (s, 1, String.size s - 2)
        else s
      val n = String.size inner
      val buf = ByteBuf.new n
      fun lp i =
        if i >= n then ByteBuf.toVector buf
        else
          let val c = String.sub (inner, i)
          in
            if c = #"\"" andalso i + 1 < n andalso String.sub (inner, i + 1) = #"\"" then
              (ByteBuf.pushIntByte (buf, 0x22); lp (i + 2))
            else if c = #"\\" andalso i + 1 < n then
              let val c1 = String.sub (inner, i + 1)
              in
                if c1 = #"\\" then (ByteBuf.pushIntByte (buf, 0x5C); lp (i + 2))
                else if i + 3 < n
                        andalso c1 >= #"0" andalso c1 <= #"7"
                        andalso String.sub (inner, i + 2) >= #"0" andalso String.sub (inner, i + 2) <= #"7"
                        andalso String.sub (inner, i + 3) >= #"0" andalso String.sub (inner, i + 3) <= #"7" then
                  let val v = (Char.ord c1 - 48) * 64 + (Char.ord (String.sub (inner, i + 2)) - 48) * 8 + (Char.ord (String.sub (inner, i + 3)) - 48)
                  in ByteBuf.pushIntByte (buf, v mod 256); lp (i + 4) end
                else (ByteBuf.pushIntByte (buf, Char.ord c1); lp (i + 2))
              end
            else (ByteBuf.pushIntByte (buf, Char.ord c); lp (i + 1))
          end
    in lp 0 end

  fun bytesCsv (v : Word8Vector.vector) : string =
    let
      val n = Word8Vector.length v
      val items = List.tabulate (n, fn i => Int.toString (Word8.toInt (Word8Vector.sub (v, i))))
    in
      if n = 0 then "0"
      else Int.toString n ^ ", " ^ String.concatWith ", " items
    end

  fun textKindCsv k =
    case k of
      M.TextEvent => "Text_t" | M.Copyright => "Copyright_t" | M.TrackName => "Title_t"
    | M.InstrumentName => "Instrument_name_t" | M.Lyric => "Lyric_t" | M.Marker => "Marker_t"
    | M.CuePoint => "Cue_point_t" | M.ProgramName => "Program_name_t" | M.DeviceName => "Device_name_t"

  fun toMidiCsv (doc : S.smf) : string =
    let
      val fmtInt = case #format doc of S.Format0 => 0 | S.Format1 => 1 | S.Format2 => 2
      val divInt =
        case #division doc of
          S.Ppqn p => p
        | S.Smpte {rate, ticksPerFrame} =>
            let val hi = case rate of M.Fps24 => 256 - 24 | M.Fps25 => 256 - 25 | M.Fps29_97Drop => 256 - 29 | M.Fps30 => 256 - 30
            in hi * 256 + ticksPerFrame end
      val linesRev = ref ["0, 0, Header, " ^ Int.toString fmtInt ^ ", " ^ Int.toString (length (#tracks doc)) ^ ", " ^ Int.toString divInt]
      fun emit s = linesRev := s :: !linesRev

      fun emitTrack (trkNum, trk : S.track) =
        let
          val tn = Int.toString trkNum
          val () = emit (tn ^ ", 0, Start_track")
          val sawEnd = ref false
          val lastT = ref (IntInf.fromInt 0)
          val () = List.app (fn {tick, event, ...} =>
            let
              val () = lastT := tick
              val tk = IntInf.toString tick
              val pfx = tn ^ ", " ^ tk ^ ", "
            in
              case event of
                M.SmfChannel (M.NoteOff {channel, key, velocity}) =>
                  emit (pfx ^ "Note_off_c, " ^ Int.toString channel ^ ", " ^ Int.toString key ^ ", " ^ Int.toString velocity)
              | M.SmfChannel (M.NoteOn {channel, key, velocity}) =>
                  emit (pfx ^ "Note_on_c, " ^ Int.toString channel ^ ", " ^ Int.toString key ^ ", " ^ Int.toString velocity)
              | M.SmfChannel (M.PolyPressure {channel, key, pressure}) =>
                  emit (pfx ^ "Poly_aftertouch_c, " ^ Int.toString channel ^ ", " ^ Int.toString key ^ ", " ^ Int.toString pressure)
              | M.SmfChannel (M.ControlChange {channel, controller, value}) =>
                  emit (pfx ^ "Control_c, " ^ Int.toString channel ^ ", " ^ Int.toString controller ^ ", " ^ Int.toString value)
              | M.SmfChannel (M.ProgramChange {channel, program}) =>
                  emit (pfx ^ "Program_c, " ^ Int.toString channel ^ ", " ^ Int.toString program)
              | M.SmfChannel (M.ChannelPressure {channel, pressure}) =>
                  emit (pfx ^ "Channel_aftertouch_c, " ^ Int.toString channel ^ ", " ^ Int.toString pressure)
              | M.SmfChannel (M.PitchBend {channel, value}) =>
                  emit (pfx ^ "Pitch_bend_c, " ^ Int.toString channel ^ ", " ^ Int.toString value)
              | M.SmfSysEx payload =>
                  let val withF7 = Word8Vector.concat [payload, Word8Vector.fromList [0wxF7]]
                  in emit (pfx ^ "System_exclusive, " ^ bytesCsv withF7) end
              | M.SmfEscape raw =>
                  emit (pfx ^ "System_exclusive_packet, " ^ bytesCsv raw)
              | M.SmfMeta (M.MetaSequenceNumber opt) =>
                  emit (pfx ^ "Sequence_number, " ^ Int.toString (Option.getOpt (opt, 0)))
              | M.SmfMeta (M.MetaText {kind, raw, ...}) =>
                  emit (pfx ^ textKindCsv kind ^ ", " ^ csvQuoteText raw)
              | M.SmfMeta (M.MetaChannelPrefix ch) =>
                  emit (pfx ^ "Channel_prefix, " ^ Int.toString ch)
              | M.SmfMeta (M.MetaPort pt) =>
                  emit (pfx ^ "MIDI_port, " ^ Int.toString pt)
              | M.SmfMeta M.MetaEndOfTrack =>
                  (sawEnd := true; emit (pfx ^ "End_track"))
              | M.SmfMeta (M.MetaTempo us) =>
                  emit (pfx ^ "Tempo, " ^ Int.toString us)
              | M.SmfMeta (M.MetaSmpteOffset t) =>
                  let val hr = (case #rate t of M.Fps24 => 0 | M.Fps25 => 32 | M.Fps29_97Drop => 64 | M.Fps30 => 96) + #hours t
                  in emit (pfx ^ "SMPTE_offset, " ^ Int.toString hr ^ ", " ^ Int.toString (#minutes t) ^ ", " ^ Int.toString (#seconds t) ^ ", " ^ Int.toString (#frames t) ^ ", " ^ Int.toString (#subframes t)) end
              | M.SmfMeta (M.MetaTimeSignature {numerator, denomExp, clocksPerClick, thirtySecondsPerQuarter}) =>
                  emit (pfx ^ "Time_signature, " ^ Int.toString numerator ^ ", " ^ Int.toString denomExp ^ ", " ^ Int.toString clocksPerClick ^ ", " ^ Int.toString thirtySecondsPerQuarter)
              | M.SmfMeta (M.MetaKeySignature {sharpsFlats, isMinor}) =>
                  let val sfStr = if sharpsFlats < 0 then "-" ^ Int.toString (~sharpsFlats) else Int.toString sharpsFlats
                  in emit (pfx ^ "Key_signature, " ^ sfStr ^ ", \"" ^ (if isMinor then "minor" else "major") ^ "\"") end
              | M.SmfMeta (M.MetaSequencerSpecific data) =>
                  emit (pfx ^ "Sequencer_specific, " ^ bytesCsv data)
              | M.SmfMeta (M.MetaUnknown {tag, data}) =>
                  emit (pfx ^ "Unknown_meta_event, " ^ Int.toString tag ^ ", " ^ bytesCsv data)
            end) (#events trk)
          val () = if not (!sawEnd) then emit (tn ^ ", " ^ IntInf.toString (!lastT) ^ ", End_track") else ()
        in () end

      fun emitAll (_, []) = ()
        | emitAll (i, t :: ts) = (emitTrack (i, t); emitAll (i + 1, ts))
      val () = emitAll (1, #tracks doc)
      val () = emit "0, 0, End_of_file"
    in String.concatWith "\n" (List.rev (!linesRev)) ^ "\n" end

  fun splitCsvLine (line : string) : string list =
    let
      val n = String.size line
      fun lp (i, inQ, start, acc) =
        if i >= n then List.rev (Ascii.trim (String.substring (line, start, n - start)) :: acc)
        else
          let val c = String.sub (line, i)
          in
            if c = #"\"" then
              if inQ andalso i + 1 < n andalso String.sub (line, i + 1) = #"\"" then lp (i + 2, true, start, acc)
              else lp (i + 1, not inQ, start, acc)
            else if c = #"," andalso not inQ then
              lp (i + 1, false, i + 1, Ascii.trim (String.substring (line, start, i - start)) :: acc)
            else lp (i + 1, inQ, start, acc)
          end
    in lp (0, false, 0, []) end

  fun pInt s =
    Option.getOpt (Int.fromString (String.translate (fn #"-" => "~" | c => String.str c) (Ascii.trim s)) handle Overflow => NONE, 0)
  fun pIntInf s =
    Option.getOpt (IntInf.fromString (String.translate (fn #"-" => "~" | c => String.str c) (Ascii.trim s)) handle Overflow => NONE, IntInf.fromInt 0)

  fun fromMidiCsv (src : string) : S.smf =
    let
      val lines = String.fields (fn c => c = #"\n") src
      val fmtRef = ref S.Format1
      val divRef = ref (S.Ppqn 480)
      val tracksMapRev = ref ([] : (int * S.track_event list ref) list)

      fun trackRefFor tn =
        case List.find (fn (k, _) => k = tn) (!tracksMapRev) of
          SOME (_, r) => r
        | NONE => let val r = ref [] in tracksMapRev := (tn, r) :: !tracksMapRev; r end

      fun addEv (tn, tick, ev) =
        let val r = trackRefFor tn
        in r := {delta = 0, tick = IntInf.max (IntInf.fromInt 0, tick), event = ev} :: !r end

      fun parseBytesField xs =
        Word8Vector.fromList (List.map (fn s => Word8.fromInt (pInt s mod 256)) xs)

      val () = List.app (fn raw =>
        let val l = Ascii.trim raw
        in
          if l = "" orelse String.isPrefix "#" l orelse String.isPrefix ";" l then ()
          else
            case splitCsvLine l of
              tnS :: tkS :: kind :: rest =>
                let val tn = pInt tnS val tk = pIntInf tkS
                in
                  case (kind, rest) of
                    ("Header", fS :: _ :: dS :: _) =>
                      (fmtRef := (case pInt fS of 0 => S.Format0 | 2 => S.Format2 | _ => S.Format1);
                       let val dv = pInt dS
                       in
                         divRef := (if dv < 0x8000 then S.Ppqn (Int.max (1, dv))
                                    else
                                      let
                                        val hiSigned = (dv div 256) - 256
                                        val rate =
                                          case hiSigned of
                                            ~24 => M.Fps24
                                          | ~25 => M.Fps25
                                          | ~29 => M.Fps29_97Drop
                                          | ~30 => M.Fps30
                                          | _ => M.Fps24
                                      in S.Smpte {rate = rate, ticksPerFrame = Int.max (1, dv mod 256)} end)
                       end)
                  | ("Start_track", _) => ignore (trackRefFor tn)
                  | ("End_track", _) => addEv (tn, tk, M.SmfMeta M.MetaEndOfTrack)
                  | ("End_of_file", _) => ()
                  | ("Note_off_c", c :: k :: v :: _) => addEv (tn, tk, M.SmfChannel (M.NoteOff {channel = pInt c, key = pInt k, velocity = pInt v}))
                  | ("Note_on_c", c :: k :: v :: _) => addEv (tn, tk, M.SmfChannel (M.NoteOn {channel = pInt c, key = pInt k, velocity = pInt v}))
                  | ("Poly_aftertouch_c", c :: k :: v :: _) => addEv (tn, tk, M.SmfChannel (M.PolyPressure {channel = pInt c, key = pInt k, pressure = pInt v}))
                  | ("Control_c", c :: k :: v :: _) => addEv (tn, tk, M.SmfChannel (M.ControlChange {channel = pInt c, controller = pInt k, value = pInt v}))
                  | ("Program_c", c :: p :: _) => addEv (tn, tk, M.SmfChannel (M.ProgramChange {channel = pInt c, program = pInt p}))
                  | ("Channel_aftertouch_c", c :: v :: _) => addEv (tn, tk, M.SmfChannel (M.ChannelPressure {channel = pInt c, pressure = pInt v}))
                  | ("Pitch_bend_c", c :: v :: _) => addEv (tn, tk, M.SmfChannel (M.PitchBend {channel = pInt c, value = pInt v}))
                  | ("Tempo", us :: _) => addEv (tn, tk, M.SmfMeta (M.MetaTempo (Int.max (1, Int.min (16777215, pInt us)))))
                  | ("Time_signature", num :: de :: cc :: bb :: _) =>
                      addEv (tn, tk, M.SmfMeta (M.MetaTimeSignature {numerator = Int.max (1, pInt num), denomExp = Int.max (0, Int.min (8, pInt de)), clocksPerClick = pInt cc, thirtySecondsPerQuarter = pInt bb}))
                  | ("Key_signature", sf :: modeS :: _) =>
                      addEv (tn, tk, M.SmfMeta (M.MetaKeySignature {sharpsFlats = pInt sf, isMinor = String.isSubstring "minor" (Ascii.toLower modeS)}))
                  | ("Channel_prefix", ch :: _) => addEv (tn, tk, M.SmfMeta (M.MetaChannelPrefix (pInt ch)))
                  | ("MIDI_port", pt :: _) => addEv (tn, tk, M.SmfMeta (M.MetaPort (pInt pt)))
                  | ("Sequence_number", sn :: _) => addEv (tn, tk, M.SmfMeta (M.MetaSequenceNumber (SOME (pInt sn))))
                  | ("SMPTE_offset", hr :: mn :: sc :: fr :: sf :: _) =>
                      let val h = pInt hr
                          val r = case (h div 32) mod 4 of 0 => M.Fps24 | 1 => M.Fps25 | 2 => M.Fps29_97Drop | _ => M.Fps30
                      in addEv (tn, tk, M.SmfMeta (M.MetaSmpteOffset {rate = r, hours = h mod 32, minutes = pInt mn, seconds = pInt sc, frames = pInt fr, subframes = pInt sf})) end
                  | ("System_exclusive", _ :: bs) =>
                      let val raw = parseBytesField bs
                          val rn = Word8Vector.length raw
                          val stripped = if rn > 0 andalso Word8Vector.sub (raw, rn - 1) = 0wxF7 then Word8VectorSlice.vector (Word8VectorSlice.slice (raw, 0, SOME (rn - 1))) else raw
                      in addEv (tn, tk, M.SmfSysEx stripped) end
                  | ("System_exclusive_packet", _ :: bs) => addEv (tn, tk, M.SmfEscape (parseBytesField bs))
                  | ("Sequencer_specific", _ :: bs) => addEv (tn, tk, M.SmfMeta (M.MetaSequencerSpecific (parseBytesField bs)))
                  | ("Unknown_meta_event", tag :: _ :: bs) => addEv (tn, tk, M.SmfMeta (M.MetaUnknown {tag = pInt tag, data = parseBytesField bs}))
                  | (tkStr, txtS :: _) =>
                      let
                        val tkOpt =
                          case tkStr of
                            "Text_t" => SOME M.TextEvent | "Copyright_t" => SOME M.Copyright | "Title_t" => SOME M.TrackName
                          | "Instrument_name_t" => SOME M.InstrumentName | "Lyric_t" => SOME M.Lyric | "Marker_t" => SOME M.Marker
                          | "Cue_point_t" => SOME M.CuePoint | "Program_name_t" => SOME M.ProgramName | "Device_name_t" => SOME M.DeviceName
                          | _ => NONE
                      in
                        case tkOpt of
                          SOME tkK =>
                            let val rawB = csvUnquoteText txtS
                            in addEv (tn, tk, M.SmfMeta (M.MetaText {kind = tkK, raw = rawB, text = Byte.bytesToString rawB})) end
                        | NONE => ()
                      end
                  | _ => ()
                end
            | _ => ()
        end) lines

      val tracks = List.map (fn (_, r) => S.makeTrack (S.recomputeDeltas (List.rev (!r)))) (List.rev (!tracksMapRev))
    in {format = !fmtRef, division = !divRef, tracks = tracks, extraChunks = []} end

  (* ---- JSON & MMA MIDI-XML Interchange ---- *)

  fun toJson (doc : S.smf) : J.value =
    let
      val fmtInt = case #format doc of S.Format0 => 0 | S.Format1 => 1 | S.Format2 => 2
      val divJ =
        case #division doc of
          S.Ppqn p => J.Object [("ppqn", J.int p)]
        | S.Smpte {rate, ticksPerFrame} =>
            J.Object [("smpteFps", J.Number (Real.toString (M.smpteRateFps rate))), ("ticksPerFrame", J.int ticksPerFrame)]
      val csvLines = List.filter (fn s => s <> "") (String.fields (fn c => c = #"\n") (toMidiCsv doc))
    in
      J.Object [
        ("format", J.int fmtInt),
        ("division", divJ),
        ("trackCount", J.int (length (#tracks doc))),
        ("midicsv", J.Array (List.map J.String csvLines))
      ]
    end

  fun fromJson (jv : J.value) : S.smf =
    case jv of
      J.Object fs =>
        (case List.find (fn (k, _) => k = "midicsv") fs of
           SOME (_, J.Array xs) =>
             fromMidiCsv (String.concatWith "\n" (List.mapPartial (fn J.String s => SOME s | _ => NONE) xs))
         | _ => MidiError.fail (MidiError.SyntaxError, "MIDI-JSON", "missing midicsv array in MIDI JSON"))
    | _ => MidiError.fail (MidiError.SyntaxError, "MIDI-JSON", "expected JSON object")

  fun toXml (doc : S.smf) : Xml.document =
    let
      val fmtInt = case #format doc of S.Format0 => 0 | S.Format1 => 1 | S.Format2 => 2
      val divInt = case #division doc of S.Ppqn p => p | S.Smpte {ticksPerFrame, ...} => ticksPerFrame
      val csvLines = List.filter (fn s => s <> "") (String.fields (fn c => c = #"\n") (toMidiCsv doc))
      val evNodes = List.map (fn ln => Xml.Element (XmlBuild.el "Event" [] [XmlBuild.txt ln])) csvLines
      val root = XmlBuild.el "MIDIFile" [
        XmlBuild.attr ("format", Int.toString fmtInt),
        XmlBuild.attr ("tracks", Int.toString (length (#tracks doc))),
        XmlBuild.attr ("ticksPerBeat", Int.toString divInt)
      ] evNodes
    in XmlBuild.doc root end

  fun fromXml (doc : Xml.document) : S.smf =
    let
      val lines = List.map Xml.textContent (Xml.childElements (#root doc))
    in fromMidiCsv (String.concatWith "\n" lines) end

  (* ---- Pretty Tabular Score Dump ---- *)

  fun toPretty (width : int) (doc : S.smf) : string =
    let
      val tl = MidiTimeline.fromSmf doc
      val fmtStr = case #format doc of S.Format0 => "Format 0" | S.Format1 => "Format 1" | S.Format2 => "Format 2"
      val divStr = case #division doc of S.Ppqn p => Int.toString p ^ " PPQN" | S.Smpte {rate, ticksPerFrame} => Real.toString (M.smpteRateFps rate) ^ " fps x " ^ Int.toString ticksPerFrame
      val hdr = Pretty.text ("MIDI " ^ fmtStr ^ " | " ^ divStr ^ " | " ^ Int.toString (length (#tracks doc)) ^ " track(s) | " ^ Real.fmt (StringCvt.FIX (SOME 2)) (MidiTimeline.durationSeconds tl) ^ "s")

      fun describeEv (ev : M.smf_event) : string =
        case ev of
          M.SmfChannel (M.NoteOn {channel, key, velocity}) =>
            "ch" ^ Int.toString channel ^ " NoteOn " ^ Option.getOpt (M.noteName key, Int.toString key) ^ " vel=" ^ Int.toString velocity
        | M.SmfChannel (M.NoteOff {channel, key, velocity}) =>
            "ch" ^ Int.toString channel ^ " NoteOff " ^ Option.getOpt (M.noteName key, Int.toString key) ^ " vel=" ^ Int.toString velocity
        | M.SmfChannel (M.ProgramChange {channel, program}) =>
            "ch" ^ Int.toString channel ^ " Program " ^ Int.toString program ^ " (" ^ Option.getOpt (MidiGm.programName program, "?") ^ ")"
        | M.SmfChannel (M.ControlChange {channel, controller, value}) =>
            "ch" ^ Int.toString channel ^ " CC#" ^ Int.toString controller ^ " (" ^ Option.getOpt (MidiGm.controllerName controller, "") ^ ")=" ^ Int.toString value
        | M.SmfChannel (M.PitchBend {channel, value}) =>
            "ch" ^ Int.toString channel ^ " PitchBend " ^ Int.toString (M.signedPitchBend value)
        | M.SmfChannel (M.PolyPressure {channel, key, pressure}) =>
            "ch" ^ Int.toString channel ^ " PolyPress " ^ Option.getOpt (M.noteName key, Int.toString key) ^ "=" ^ Int.toString pressure
        | M.SmfChannel (M.ChannelPressure {channel, pressure}) =>
            "ch" ^ Int.toString channel ^ " ChanPress=" ^ Int.toString pressure
        | M.SmfMeta (M.MetaTempo us) =>
            "Tempo " ^ Real.fmt (StringCvt.FIX (SOME 1)) (M.microsToBpm us) ^ " BPM (" ^ Int.toString us ^ " us)"
        | M.SmfMeta (M.MetaTimeSignature {numerator, denomExp, ...}) =>
            let
              fun p2 0 = 1 | p2 k = 2 * p2 (k - 1)
              val de = Int.max (0, Int.min (16, denomExp))
            in "TimeSig " ^ Int.toString numerator ^ "/" ^ Int.toString (p2 de) end
        | M.SmfMeta (M.MetaKeySignature ks) => "KeySig " ^ M.keySignatureName ks
        | M.SmfMeta (M.MetaText {kind, text, ...}) => textKindCsv kind ^ " \"" ^ text ^ "\""
        | M.SmfMeta M.MetaEndOfTrack => "EndOfTrack"
        | M.SmfSysEx payload => "SysEx (" ^ Int.toString (Word8Vector.length payload) ^ " bytes)"
        | M.SmfEscape raw => "Escape (" ^ Int.toString (Word8Vector.length raw) ^ " bytes)"
        | M.SmfMeta _ => "Meta"

      fun renderTrack (idx, trk : S.track) =
        let
          val tHdr = Pretty.text ("-- Track " ^ Int.toString idx ^ " (" ^ Int.toString (length (#events trk)) ^ " events) --")
          val evDocs = List.map (fn {tick, event, ...} =>
            let val {bar, beat, tick = subT} = MidiTimeline.tickToBarBeatTick (tl, tick)
            in Pretty.text ("  " ^ Int.toString bar ^ ":" ^ Int.toString beat ^ ":" ^ Int.toString subT ^ "  " ^ describeEv event) end) (#events trk)
          fun joinV [] = Pretty.empty | joinV [d] = d | joinV (d :: ds) = Pretty.concat [d, Pretty.hardline, joinV ds]
        in joinV (tHdr :: evDocs) end

      fun joinV [] = Pretty.empty | joinV [d] = d | joinV (d :: ds) = Pretty.concat [d, Pretty.hardline, joinV ds]
      fun walk (_, [], acc) = List.rev acc
        | walk (i, t :: ts, acc) = walk (i + 1, ts, renderTrack (i, t) :: acc)
      val all = hdr :: walk (0, #tracks doc, [])
    in Pretty.render width (joinV all) ^ "\n" end
end
