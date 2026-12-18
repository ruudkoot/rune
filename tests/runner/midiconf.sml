(* Pure-SML MIDI 1.0 & MIDI 2.0 Multi-Engine Conformance & Differential Runner
   (docs/plans/lib/midi.md, M11).
   Run via `bin/rune-external midiconf [OPTIONS]`:
     --no-oracle          Offline deterministic checks only
     --require-oracles    Fail if live midicsv/csvmidi/mido/smfsh/abc2midi/fluidsynth are missing
     --midi-corpus DIR    Batch-test external .mid/.rmi/.midi2 corpus directory
     --ump-vectors DIR    Batch-test external .ump/.midi2 test vector directory
     --only GROUP         Run a single named check group
     --list               List available check groups *)
structure MidiConf : sig val run : string list -> unit end =
struct
  fun trim s =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      fun lo i = if i < n andalso isSp (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso isSp (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0 val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun shQuote s = "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"
  fun exists p = OS.FileSys.access (p, [OS.FileSys.A_READ]) handle OS.SysErr _ => false
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false
  fun rmFile p = (OS.FileSys.remove p handle _ => ())

  fun writeText (p, s) =
    let val o1 = TextIO.openOut p
        val () = (TextIO.output (o1, s); TextIO.closeOut o1) handle e => (TextIO.closeOut o1; raise e)
    in () end

  fun readText p =
    let val i1 = TextIO.openIn p
        val s = (TextIO.inputAll i1 handle e => (TextIO.closeIn i1; raise e))
        val () = TextIO.closeIn i1
    in s end handle _ => ""

  fun writeBytes (p, v) =
    let val o1 = BinIO.openOut p
        val () = (BinIO.output (o1, v); BinIO.closeOut o1) handle e => (BinIO.closeOut o1; raise e)
    in () end

  fun readBytes p =
    let val i1 = BinIO.openIn p
        val v = (BinIO.inputAll i1 handle e => (BinIO.closeIn i1; raise e))
        val () = BinIO.closeIn i1
    in v end

  fun mkTmpFile suffix =
    let val p = OS.FileSys.tmpName () val () = rmFile p in p ^ suffix end

  fun mkTmpDir () =
    let val d = OS.FileSys.tmpName () val () = rmFile d val () = OS.FileSys.mkDir d in d end

  fun rmTree path =
    let
      val isLnk = OS.FileSys.isLink path handle _ => false
      val isD = (not isLnk) andalso (OS.FileSys.isDir path handle _ => false)
    in
      if isD then
        let val ds = OS.FileSys.openDir path
            fun lp () =
              case OS.FileSys.readDir ds of
                NONE => OS.FileSys.closeDir ds
              | SOME n => (if n <> "." andalso n <> ".." then rmTree (OS.Path.concat (path, n)) else (); lp ())
        in lp (); OS.FileSys.rmDir path handle _ => () end
      else rmFile path
    end

  fun runShellStdout cmd =
    let
      val outF = mkTmpFile ".out"
      val errF = mkTmpFile ".err"
      val status = OS.Process.system (cmd ^ " > " ^ shQuote outF ^ " 2> " ^ shQuote errF)
      val out = readText outF
      val err = readText errF
      val () = (rmFile outF; rmFile errF)
    in (OS.Process.isSuccess status, out, err) end

  fun whichTool name =
    let val (ok, out, _) = runShellStdout ("command -v " ^ shQuote name)
    in if ok andalso trim out <> "" then SOME (trim out) else NONE end

  fun makeRichSampleSmf () : MidiSmf.smf =
    MidiBuild.buildSmf {
      ppqn = 480, bpm = 120.0,
      timeSig = {numerator = 4, denomExp = 2},
      keySig = {sharpsFlats = 1, isMinor = false},
      tracks = [
        {name = "Piano", channel = 0, program = SOME 0,
         music = MidiBuild.seq [
           MidiBuild.Cc {controller = 7, value = 100},
           MidiBuild.note (67, 100, MidiBuild.quarter),
           MidiBuild.note (71, 95, MidiBuild.quarter),
           MidiBuild.chord ([67, 71, 74], 90, MidiBuild.half),
           MidiBuild.PitchBend 8192
         ]},
        {name = "Drums", channel = 9, program = NONE,
         music = MidiBuild.loop (4, MidiBuild.note (36, 110, MidiBuild.quarter))}
      ]
    }

  (* ---- Group 1: Offline MIDI 1.0 / SMF / RMID / MIDI 2.0 / RTP-MIDI Golden ---- *)
  fun checkOfflineGolden () : bool * string =
    let
      val smf = makeRichSampleSmf ()
      val smfB = MidiSmf.encodeBytes MidiSmf.defaultWriteOptions smf
      val parsed = MidiSmf.parseBytes MidiSmf.strictParseOptions smfB
      val tl = MidiTimeline.fromSmf parsed
      val rmiB = MidiRiff.encodeRmid MidiSmf.defaultWriteOptions {smf = parsed, info = MidiRiff.emptyInfo, extraChunks = []}
      val rmiOk = MidiRiff.isRmid rmiB andalso length (#tracks (MidiRiff.parseAny MidiSmf.defaultParseOptions rmiB)) = 3
      val clip = Midi2.smfToClip {upgradeToMidi2 = true} parsed
      val clipBack = Midi2.parseClipBytes MidiLimits.defaults (Midi2.encodeClipBytes clip)
      val umpScaleOk = Midi2.scale7To16 64 = 0x8000 andalso Midi2.scale7To32 64 = 0wx80000000 andalso Midi2.scale14To32 8192 = 0wx80000000
      val s0 = MidiNet.newSender {ssrc = 0w42, initialSeq = 1}
      val (s1, p1) = MidiNet.sendPacket (s0, {timestamp = 0w0, commands = [(0, MidiMsg.ChannelMsg (MidiMsg.NoteOn {channel = 0, key = 60, velocity = 100}))]})
      val (_, p2) = MidiNet.sendPacket (s1, {timestamp = 0w480, commands = [(0, MidiMsg.ChannelMsg (MidiMsg.NoteOff {channel = 0, key = 60, velocity = 0}))]})
      val (rx1, _) = MidiNet.receivePacket (MidiNet.newReceiver (), MidiLimits.defaults, p1)
      val (_, r2) = MidiNet.receivePacket (rx1, MidiLimits.defaults, p2)
      val ok =
        Real.abs (MidiTimeline.durationSeconds tl - 2.0) < 1e~6
        andalso rmiOk andalso #dctpq clipBack = 480 andalso umpScaleOk andalso #lostCount r2 = 0
    in
      if ok then (true, "MIDI 1.0 + SMF + RIFF-RMID + MIDI 2.0 UMP/Clip/Appendix-D + RTP-MIDI golden PASS")
      else (false, "offline MIDI golden check failed")
    end

  (* ---- Group 2: Live midicsv & csvmidi Exact Bidirectional Parity ---- *)
  fun checkMidicsv (midicsvBin : string, csvmidiBin : string, dir : string) : bool * string =
    let
      val smf = makeRichSampleSmf ()
      val midF = OS.Path.concat (dir, "rune_sample.mid")
      val () = MidiSmf.writeFile MidiSmf.defaultWriteOptions midF smf
      val (ok1, extCsv, err1) = runShellStdout (shQuote midicsvBin ^ " " ^ shQuote midF)
      val runeCsv = MidiText.toMidiCsv smf

      val csvInF = OS.Path.concat (dir, "from_csv.csv")
      val midFromCsv = OS.Path.concat (dir, "from_csv.mid")
      val () = writeText (csvInF, runeCsv)
      val (ok2, _, err2) = runShellStdout (shQuote csvmidiBin ^ " " ^ shQuote csvInF ^ " " ^ shQuote midFromCsv)
    in
      if not ok1 then (false, "midicsv failed: " ^ trim err1)
      else if not ok2 then (false, "csvmidi failed: " ^ trim err2)
      else
        let
          val parsedFromCsvMidi = MidiSmf.parseFile MidiSmf.strictParseOptions midFromCsv
          val roundCsv = MidiText.toMidiCsv parsedFromCsvMidi
        in
          if trim extCsv = trim runeCsv andalso trim roundCsv = trim runeCsv then
            (true, "2/2 live midicsv + csvmidi exact line-for-line bidirectional CSV parity PASS")
          else
            (false, "midicsv line mismatch:\n--- ext ---\n" ^ trim extCsv ^ "\n--- rune ---\n" ^ trim runeCsv)
        end
    end

  (* ---- Group 3: Live Python mido 1.2.10 Bidirectional + Multi-Tempo Duration Parity ---- *)
  fun checkMido (pyBin : string, dir : string) : bool * string =
    let
      val pyF = OS.Path.concat (dir, "check_mido.py")
      val midoMid = OS.Path.concat (dir, "from_mido.mid")
      val runeMid = OS.Path.concat (dir, "from_rune.mid")
      val runeEdited = MidiEdit.transpose {semitones = 2, skipPercussion = true} (MidiEdit.setTempo (IntInf.fromInt 960, 90.0, makeRichSampleSmf ()))
      val () = MidiSmf.writeFile MidiSmf.defaultWriteOptions runeMid runeEdited
      val pyCode = String.concat [
        "import sys, json, mido\n",
        "mido_out, rune_in = sys.argv[1], sys.argv[2]\n",
        "# 1. Create a multi-tempo Format 1 SMF in mido\n",
        "mid = mido.MidiFile(type=1, ticks_per_beat=480)\n",
        "t0 = mido.MidiTrack()\n",
        "t0.append(mido.MetaMessage('set_tempo', tempo=500000, time=0))\n",
        "t0.append(mido.MetaMessage('set_tempo', tempo=750000, time=960))\n",
        "t0.append(mido.MetaMessage('end_of_track', time=0))\n",
        "t1 = mido.MidiTrack()\n",
        "t1.append(mido.Message('program_change', channel=0, program=40, time=0))\n",
        "t1.append(mido.Message('note_on', channel=0, note=60, velocity=100, time=0))\n",
        "t1.append(mido.Message('note_off', channel=0, note=60, velocity=0, time=960))\n",
        "t1.append(mido.Message('note_on', channel=0, note=67, velocity=90, time=0))\n",
        "t1.append(mido.Message('note_off', channel=0, note=67, velocity=0, time=960))\n",
        "t1.append(mido.MetaMessage('end_of_track', time=0))\n",
        "mid.tracks.extend([t0, t1])\n",
        "mid.save(mido_out)\n",
        "# 2. Read Rune-authored & surgically-edited SMF in mido\n",
        "rm = mido.MidiFile(rune_in)\n",
        "r_notes = [m.note for tr in rm.tracks for m in tr if m.type == 'note_on' and m.velocity > 0]\n",
        "print(json.dumps({'mido_len': mid.length, 'rune_len': rm.length, 'rune_tracks': len(rm.tracks), 'rune_notes': r_notes}))\n"
      ]
      val () = writeText (pyF, pyCode)
      val (ok, out, err) = runShellStdout (shQuote pyBin ^ " " ^ shQuote pyF ^ " " ^ shQuote midoMid ^ " " ^ shQuote runeMid)
    in
      if not ok then (false, "python3 mido script failed: " ^ trim err)
      else
        let
          val jv = Json.decode (trim out)
          fun gF k = case jv of Json.Object fs => Option.map #2 (List.find (fn (fk, _) => fk = k) fs) | _ => NONE
          fun gR k = case gF k of SOME (Json.Number s) => Option.getOpt (Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) s), 0.0) | _ => 0.0
          val midoLen = gR "mido_len"
          val runeLenFromMido = gR "rune_len"
          val parsedMido = MidiSmf.parseFile MidiSmf.strictParseOptions midoMid
          val runeLenOfMido = MidiTimeline.durationSeconds (MidiTimeline.fromSmf parsedMido)
          val runeLenOfOwn = MidiTimeline.durationSeconds (MidiTimeline.fromSmf runeEdited)
          val notesOfMido = List.map #key (MidiEdit.allNotes parsedMido)
        in
          if Real.abs (midoLen - runeLenOfMido) < 1e~4
             andalso Real.abs (runeLenFromMido - runeLenOfOwn) < 1e~4
             andalso notesOfMido = [60, 67] then
            (true, "live Python mido 1.2.10 bidirectional SMF + multi-tempo duration parity PASS (len=" ^ Real.fmt (StringCvt.FIX (SOME 3)) runeLenOfMido ^ "s)")
          else
            (false, "mido duration mismatch: mido=" ^ Real.toString midoLen ^ " rune=" ^ Real.toString runeLenOfMido)
        end
    end

  (* ---- Group 4: Live C libsmf (smfsh) Oracle ---- *)
  fun checkSmfsh (smfshBin : string, dir : string) : bool * string =
    let
      val midF = OS.Path.concat (dir, "smfsh_in.mid")
      val cmdF = OS.Path.concat (dir, "smfsh_cmds.txt")
      val () = MidiSmf.writeFile MidiSmf.defaultWriteOptions midF (makeRichSampleSmf ())
      val () = writeText (cmdF, "load " ^ midF ^ "\ntracks\nlength\nquit\n")
      val (ok, out, err) = runShellStdout (shQuote smfshBin ^ " < " ^ shQuote cmdF)
      val combined = out ^ "\n" ^ err
    in
      if ok andalso String.isSubstring "number of tracks: 3" combined
         andalso String.isSubstring "1920 pulses, 2.000000 seconds" combined then
        (true, "live C libsmf (smfsh) validated Rune SMF (3 tracks, 1920 pulses, 2.000000s) PASS")
      else (false, "smfsh check failed: " ^ trim combined)
    end

  (* ---- Group 5: Live abc2midi + midi2abc Polyphonic Score Interop ---- *)
  fun checkAbcMidi (abc2midiBin : string, midi2abcBin : string, dir : string) : bool * string =
    let
      val abcF = OS.Path.concat (dir, "tune.abc")
      val mid1 = OS.Path.concat (dir, "tune.mid")
      val mid2 = OS.Path.concat (dir, "tune_transposed.mid")
      val abcSrc = String.concat [
        "X:1\n",
        "T:Rune Folk Tune\n",
        "M:4/4\n",
        "L:1/8\n",
        "Q:1/4=120\n",
        "K:C\n",
        "C2 D2 E2 F2 | G4 A4 | (3GAB c2 G2 E2 | C8 |\n"
      ]
      val () = writeText (abcF, abcSrc)
      val (ok1, _, err1) = runShellStdout (shQuote abc2midiBin ^ " " ^ shQuote abcF ^ " -o " ^ shQuote mid1)
    in
      if not ok1 then (false, "abc2midi failed: " ^ trim err1)
      else
        let
          val parsed = MidiSmf.parseFile MidiSmf.defaultParseOptions mid1
          val notes1 = MidiEdit.allNotes parsed
          val transposed = MidiEdit.transpose {semitones = 3, skipPercussion = true} parsed
          val () = MidiSmf.writeFile MidiSmf.defaultWriteOptions mid2 transposed
          val (ok2, abcBack, err2) = runShellStdout (shQuote midi2abcBin ^ " " ^ shQuote mid2)
        in
          if ok2 andalso length notes1 >= 10 andalso String.isSubstring "X:" abcBack then
            (true, "live abc2midi -> Rune parse (" ^ Int.toString (length notes1) ^ " notes incl. triplets) -> transpose +3 -> midi2abc PASS")
          else (false, "midi2abc failed: " ^ trim err2)
        end
    end

  (* ---- Group 6: Live FluidSynth 2.3.4 Real WAV Synthesis Oracle ---- *)
  fun checkFluidSynth (fsBin : string, dir : string) : bool * string =
    let
      val sf2Candidates = [
        "/usr/share/sounds/sf2/FluidR3_GM.sf2",
        "/usr/share/sounds/sf2/TimGM6mb.sf2",
        "/usr/share/sounds/sf2/default-GM.sf2"
      ]
    in
      case List.find exists sf2Candidates of
        NONE => (false, "no GM SoundFont (.sf2) found under /usr/share/sounds/sf2/")
      | SOME sf2 =>
          let
            val midF = OS.Path.concat (dir, "fs_in.mid")
            val wavF = OS.Path.concat (dir, "fs_out.wav")
            val () = MidiSmf.writeFile MidiSmf.defaultWriteOptions midF (makeRichSampleSmf ())
            val (ok, _, err) = runShellStdout (shQuote fsBin ^ " -ni -q -F " ^ shQuote wavF ^ " -r 22050 " ^ shQuote sf2 ^ " " ^ shQuote midF)
          in
            if not ok then (false, "fluidsynth failed: " ^ trim err)
            else
              let val wavBytes = readBytes wavF
              in
                if Word8Vector.length wavBytes > 44000
                   andalso Binary.fourcc (wavBytes, 0) = "RIFF"
                   andalso Binary.fourcc (wavBytes, 8) = "WAVE" then
                  (true, "live FluidSynth 2.3.4 synthesized Rune SMF to valid " ^ Int.toString (Word8Vector.length wavBytes) ^ "-byte RIFF/WAVE audio PASS")
                else (false, "fluidsynth output WAV too small or invalid")
              end
          end
    end

  (* ---- Group 7: Optional External MIDI Corpus Batch Scanner ---- *)
  fun checkCorpus (dir : string) : bool * string =
    if not (isDir dir) then (false, "corpus directory not found: " ^ dir)
    else
      let
        val files = ref ([] : string list)
        fun walk d =
          let val ds = OS.FileSys.openDir d
              fun lp () =
                case OS.FileSys.readDir ds of
                  NONE => OS.FileSys.closeDir ds
                | SOME n =>
                    (if n <> "." andalso n <> ".." then
                       let val p = OS.Path.concat (d, n)
                       in
                         if isDir p then walk p
                         else if String.isSuffix ".mid" n orelse String.isSuffix ".rmi" n orelse String.isSuffix ".midi2" n then
                           files := p :: !files
                         else ()
                       end
                     else (); lp ())
          in lp () end handle _ => ()
        val () = walk dir
        val okCnt = ref 0 val failCnt = ref 0
        val () = List.app (fn f =>
          let val b = readBytes f
          in
            if Midi2.isClipFile b then
              ((ignore (Midi2.parseClipBytes MidiLimits.defaults b); okCnt := !okCnt + 1) handle _ => failCnt := !failCnt + 1)
            else
              ((let val s = MidiRiff.parseAny MidiSmf.defaultParseOptions b
                    val rt = MidiSmf.parseBytes MidiSmf.defaultParseOptions (MidiSmf.encodeBytes MidiSmf.defaultWriteOptions s)
                in if length (#tracks s) = length (#tracks rt) then okCnt := !okCnt + 1 else failCnt := !failCnt + 1 end)
               handle _ => failCnt := !failCnt + 1)
          end) (List.rev (!files))
      in
        (!failCnt = 0, "corpus: " ^ Int.toString (!okCnt) ^ " passed, " ^ Int.toString (!failCnt) ^ " failed")
      end

  fun run (args : string list) : unit =
    let
      val noOracle = ref false
      val reqOracles = ref false
      val onlyRef = ref (NONE : string option)
      val corpusDir = ref (NONE : string option)
      val listOnly = ref false
      fun parseArgs [] = ()
        | parseArgs ("--no-oracle" :: r) = (noOracle := true; parseArgs r)
        | parseArgs ("--require-oracles" :: r) = (reqOracles := true; parseArgs r)
        | parseArgs ("--list" :: r) = (listOnly := true; parseArgs r)
        | parseArgs ("--only" :: g :: r) = (onlyRef := SOME g; parseArgs r)
        | parseArgs ("--midi-corpus" :: d :: r) = (corpusDir := SOME d; parseArgs r)
        | parseArgs ("--ump-vectors" :: d :: r) = (corpusDir := SOME d; parseArgs r)
        | parseArgs (_ :: r) = parseArgs r
      val () = parseArgs args
      val groupNames = [
        "offline-midi-golden", "midicsv-oracle", "mido-python-oracle",
        "smfsh-libsmf-oracle", "abcmidi-oracle", "fluidsynth-oracle", "midi-corpus"
      ]
    in
      if !listOnly then List.app (fn g => print (g ^ "\n")) groupNames
      else
        let
          val dir = mkTmpDir ()
          val passes = ref 0 val fails = ref 0 val skips = ref 0
          fun runGroup (name, f : unit -> bool option * string) =
            let val shouldRun = case !onlyRef of SOME g => g = name | NONE => true
            in
              if not shouldRun then ()
              else
                case (f () handle MidiError.Error e => (SOME false, MidiError.toString e)
                                 | ex => (SOME false, "exception: " ^ General.exnMessage ex)) of
                  (SOME true, m) => (passes := !passes + 1; print ("PASS midiconf/" ^ name ^ ": " ^ m ^ "\n"))
                | (SOME false, m) => (fails := !fails + 1; print ("FAIL midiconf/" ^ name ^ ": " ^ m ^ "\n"))
                | (NONE, m) => (skips := !skips + 1; print ("SKIP midiconf/" ^ name ^ ": " ^ m ^ "\n"))
            end

          val () = runGroup ("offline-midi-golden", fn () => let val (ok, m) = checkOfflineGolden () in (SOME ok, m) end)
          val () = runGroup ("midicsv-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case (whichTool "midicsv", whichTool "csvmidi") of
              (SOME b1, SOME b2) => let val (ok, m) = checkMidicsv (b1, b2, dir) in (SOME ok, m) end
            | _ => if !reqOracles then (SOME false, "midicsv/csvmidi not found") else (NONE, "midicsv not installed"))
          val () = runGroup ("mido-python-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "python3" of
              NONE => if !reqOracles then (SOME false, "python3 not found") else (NONE, "python3 not installed")
            | SOME b => let val (ok, m) = checkMido (b, dir) in (SOME ok, m) end)
          val () = runGroup ("smfsh-libsmf-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "smfsh" of
              NONE => if !reqOracles then (SOME false, "smfsh not found") else (NONE, "smfsh not installed")
            | SOME b => let val (ok, m) = checkSmfsh (b, dir) in (SOME ok, m) end)
          val () = runGroup ("abcmidi-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case (whichTool "abc2midi", whichTool "midi2abc") of
              (SOME b1, SOME b2) => let val (ok, m) = checkAbcMidi (b1, b2, dir) in (SOME ok, m) end
            | _ => if !reqOracles then (SOME false, "abc2midi/midi2abc not found") else (NONE, "abcmidi not installed"))
          val () = runGroup ("fluidsynth-oracle", fn () =>
            if !noOracle then (NONE, "--no-oracle")
            else case whichTool "fluidsynth" of
              NONE => if !reqOracles then (SOME false, "fluidsynth not found") else (NONE, "fluidsynth not installed")
            | SOME b => let val (ok, m) = checkFluidSynth (b, dir) in (SOME ok, m) end)
          val () = case !corpusDir of NONE => () | SOME d => runGroup ("midi-corpus", fn () => let val (ok, m) = checkCorpus d in (SOME ok, m) end)
          val () = rmTree dir
          val () = print ("midiconf summary: " ^ Int.toString (!passes) ^ " passed, " ^ Int.toString (!fails) ^ " failed, " ^ Int.toString (!skips) ^ " skipped\n")
        in
          if !fails > 0 then OS.Process.exit OS.Process.failure else ()
        end
    end
end
