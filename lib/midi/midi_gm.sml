(* General MIDI 1 & 2 instrument/percussion and CC 0..127 catalogs
   (docs/plans/lib/midi.md, M2).

   Implements: MIDI_GM *)
structure MidiGm :> MIDI_GM =
struct
  val percussionChannel = 9
  val gm2MelodicBankMsb = 121
  val gm2PercussionBankMsb = 120

  val gm1Programs : string vector = Vector.fromList [
    "Acoustic Grand Piano", "Bright Acoustic Piano", "Electric Grand Piano", "Honky-tonk Piano",
    "Electric Piano 1", "Electric Piano 2", "Harpsichord", "Clavinet",
    "Celesta", "Glockenspiel", "Music Box", "Vibraphone",
    "Marimba", "Xylophone", "Tubular Bells", "Dulcimer",
    "Drawbar Organ", "Percussive Organ", "Rock Organ", "Church Organ",
    "Reed Organ", "Accordion", "Harmonica", "Tango Accordion",
    "Acoustic Guitar (nylon)", "Acoustic Guitar (steel)", "Electric Guitar (jazz)", "Electric Guitar (clean)",
    "Electric Guitar (muted)", "Overdriven Guitar", "Distortion Guitar", "Guitar Harmonics",
    "Acoustic Bass", "Electric Bass (finger)", "Electric Bass (pick)", "Fretless Bass",
    "Slap Bass 1", "Slap Bass 2", "Synth Bass 1", "Synth Bass 2",
    "Violin", "Viola", "Cello", "Contrabass",
    "Tremolo Strings", "Pizzicato Strings", "Orchestral Harp", "Timpani",
    "String Ensemble 1", "String Ensemble 2", "SynthStrings 1", "SynthStrings 2",
    "Choir Aahs", "Voice Oohs", "Synth Voice", "Orchestra Hit",
    "Trumpet", "Trombone", "Tuba", "Muted Trumpet",
    "French Horn", "Brass Section", "SynthBrass 1", "SynthBrass 2",
    "Soprano Sax", "Alto Sax", "Tenor Sax", "Baritone Sax",
    "Oboe", "English Horn", "Bassoon", "Clarinet",
    "Piccolo", "Flute", "Recorder", "Pan Flute",
    "Blown Bottle", "Shakuhachi", "Whistle", "Ocarina",
    "Lead 1 (square)", "Lead 2 (sawtooth)", "Lead 3 (calliope)", "Lead 4 (chiff)",
    "Lead 5 (charang)", "Lead 6 (voice)", "Lead 7 (fifths)", "Lead 8 (bass + lead)",
    "Pad 1 (new age)", "Pad 2 (warm)", "Pad 3 (polysynth)", "Pad 4 (choir)",
    "Pad 5 (bowed)", "Pad 6 (metallic)", "Pad 7 (halo)", "Pad 8 (sweep)",
    "FX 1 (rain)", "FX 2 (soundtrack)", "FX 3 (crystal)", "FX 4 (atmosphere)",
    "FX 5 (brightness)", "FX 6 (goblins)", "FX 7 (echoes)", "FX 8 (sci-fi)",
    "Sitar", "Banjo", "Shamisen", "Koto",
    "Kalimba", "Bag pipe", "Fiddle", "Shanai",
    "Tinkle Bell", "Agogo", "Steel Drums", "Woodblock",
    "Taiko Drum", "Melodic Tom", "Synth Drum", "Reverse Cymbal",
    "Guitar Fret Noise", "Breath Noise", "Seashore", "Bird Tweet",
    "Telephone Ring", "Helicopter", "Applause", "Gunshot"
  ]

  val gm1Families : string vector = Vector.fromList [
    "Piano", "Chromatic Percussion", "Organ", "Guitar",
    "Bass", "Strings", "Ensemble", "Brass",
    "Reed", "Pipe", "Synth Lead", "Synth Pad",
    "Synth Effects", "Ethnic", "Percussive", "Sound Effects"
  ]

  val gm1Percussion : string vector = Vector.fromList [
    (* 35..81 *)
    "Acoustic Bass Drum", "Bass Drum 1", "Side Stick", "Acoustic Snare",
    "Hand Clap", "Electric Snare", "Low Floor Tom", "Closed Hi-Hat",
    "High Floor Tom", "Pedal Hi-Hat", "Low Tom", "Open Hi-Hat",
    "Low-Mid Tom", "Hi-Mid Tom", "Crash Cymbal 1", "High Tom",
    "Ride Cymbal 1", "Chinese Cymbal", "Ride Bell", "Tambourine",
    "Splash Cymbal", "Cowbell", "Crash Cymbal 2", "Vibraslap",
    "Ride Cymbal 2", "Hi Bongo", "Low Bongo", "Mute Hi Conga",
    "Open Hi Conga", "Low Conga", "High Timbale", "Low Timbale",
    "High Agogo", "Low Agogo", "Cabasa", "Maracas",
    "Short Whistle", "Long Whistle", "Short Guiro", "Long Guiro",
    "Claves", "Hi Wood Block", "Low Wood Block", "Mute Cuica",
    "Open Cuica", "Mute Triangle", "Open Triangle"
  ]

  fun programName p =
    if p >= 0 andalso p < 128 then SOME (Vector.sub (gm1Programs, p)) else NONE

  fun familyName p =
    if p >= 0 andalso p < 128 then SOME (Vector.sub (gm1Families, p div 8)) else NONE

  fun percussionName k =
    if k >= 35 andalso k <= 81 then SOME (Vector.sub (gm1Percussion, k - 35)) else NONE

  val gm2Variations : ((int * int * int) * string) list = [
    ((121, 1, 0),  "Wide Acoustic Grand"),
    ((121, 2, 0),  "Dark Acoustic Grand"),
    ((121, 1, 1),  "Wide Bright Acoustic"),
    ((121, 1, 4),  "Detuned EP 1"),
    ((121, 2, 4),  "Electric Piano 1 (Velocity Mix)"),
    ((121, 3, 4),  "60s Electric Piano"),
    ((121, 1, 5),  "Detuned EP 2"),
    ((121, 1, 6),  "Coupled Harpsichord"),
    ((121, 1, 16), "Detuned Organ 1"),
    ((121, 1, 19), "Church Organ 2"),
    ((121, 1, 24), "Ukulele"),
    ((121, 1, 25), "12-String Guitar"),
    ((121, 1, 48), "Orchestra Strings"),
    ((121, 1, 56), "Dark Trumpet Soft"),
    ((120, 0, 0),  "Standard Drum Kit"),
    ((120, 0, 8),  "Room Drum Kit"),
    ((120, 0, 16), "Power Drum Kit"),
    ((120, 0, 24), "Electronic Drum Kit"),
    ((120, 0, 25), "TR-808 Drum Kit"),
    ((120, 0, 32), "Jazz Drum Kit"),
    ((120, 0, 40), "Brush Drum Kit"),
    ((120, 0, 48), "Orchestra Drum Kit"),
    ((120, 0, 56), "SFX Drum Kit")
  ]

  fun gm2ProgramName {bankMsb, bankLsb, program} =
    case List.find (fn (k, _) => k = (bankMsb, bankLsb, program)) gm2Variations of
      SOME (_, nm) => SOME nm
    | NONE =>
        if bankMsb = gm2MelodicBankMsb andalso bankLsb = 0 then programName program
        else if bankMsb = 0 andalso bankLsb = 0 then programName program
        else NONE

  fun controllerName cc =
    case cc of
      0 => SOME "Bank Select (MSB)"
    | 1 => SOME "Modulation Wheel (MSB)"
    | 2 => SOME "Breath Controller (MSB)"
    | 4 => SOME "Foot Controller (MSB)"
    | 5 => SOME "Portamento Time (MSB)"
    | 6 => SOME "Data Entry (MSB)"
    | 7 => SOME "Channel Volume (MSB)"
    | 8 => SOME "Balance (MSB)"
    | 10 => SOME "Pan (MSB)"
    | 11 => SOME "Expression Controller (MSB)"
    | 12 => SOME "Effect Control 1 (MSB)"
    | 13 => SOME "Effect Control 2 (MSB)"
    | 32 => SOME "Bank Select (LSB)"
    | 33 => SOME "Modulation Wheel (LSB)"
    | 34 => SOME "Breath Controller (LSB)"
    | 36 => SOME "Foot Controller (LSB)"
    | 37 => SOME "Portamento Time (LSB)"
    | 38 => SOME "Data Entry (LSB)"
    | 39 => SOME "Channel Volume (LSB)"
    | 40 => SOME "Balance (LSB)"
    | 42 => SOME "Pan (LSB)"
    | 43 => SOME "Expression Controller (LSB)"
    | 64 => SOME "Damper Pedal (Sustain)"
    | 65 => SOME "Portamento On/Off"
    | 66 => SOME "Sostenuto"
    | 67 => SOME "Soft Pedal"
    | 68 => SOME "Legato Footswitch"
    | 69 => SOME "Hold 2"
    | 70 => SOME "Sound Variation"
    | 71 => SOME "Timbre / Resonance"
    | 72 => SOME "Release Time"
    | 73 => SOME "Attack Time"
    | 74 => SOME "Brightness"
    | 75 => SOME "Decay Time"
    | 76 => SOME "Vibrato Rate"
    | 77 => SOME "Vibrato Depth"
    | 78 => SOME "Vibrato Delay"
    | 84 => SOME "Portamento Control"
    | 88 => SOME "High Resolution Velocity Prefix"
    | 91 => SOME "Reverb Send Level"
    | 92 => SOME "Tremolo Depth"
    | 93 => SOME "Chorus Send Level"
    | 94 => SOME "Celeste Depth"
    | 95 => SOME "Phaser Depth"
    | 96 => SOME "Data Increment"
    | 97 => SOME "Data Decrement"
    | 98 => SOME "NRPN (LSB)"
    | 99 => SOME "NRPN (MSB)"
    | 100 => SOME "RPN (LSB)"
    | 101 => SOME "RPN (MSB)"
    | 120 => SOME "All Sound Off"
    | 121 => SOME "Reset All Controllers"
    | 122 => SOME "Local Control"
    | 123 => SOME "All Notes Off"
    | 124 => SOME "Omni Mode Off"
    | 125 => SOME "Omni Mode On"
    | 126 => SOME "Mono Mode On"
    | 127 => SOME "Poly Mode On"
    | _ => if cc >= 0 andalso cc <= 127 then SOME ("Controller " ^ Int.toString cc) else NONE
end
