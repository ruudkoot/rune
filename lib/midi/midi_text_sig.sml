(* Lossless text and structured interchange for Standard MIDI Files:
   John Walker `midicsv` (`midicsv`/`csvmidi` compatible), JSON (`lib/json`),
   MMA MIDI-XML (`lib/xml`), and `lib/pretty` annotated score dumps.

   Area: Audio and MIDI

   See also: `MIDI_SMF`, `MIDI_TIMELINE`, `JSON`, `XML`, `PRETTY` *)
signature MIDI_TEXT =
sig
  (* `toMidiCsv smf` serializes `smf` in canonical John Walker `midicsv` CSV format. *)
  val toMidiCsv : MidiSmf.smf -> string

  (* `fromMidiCsv s` parses `midicsv` CSV text back into a `MidiSmf.smf`. *)
  val fromMidiCsv : string -> MidiSmf.smf

  (* `toJson smf` converts `smf` into a structured `Json.value` AST. *)
  val toJson : MidiSmf.smf -> Json.value

  (* `fromJson v` reconstructs a `MidiSmf.smf` from a `Json.value` produced by `toJson`. *)
  val fromJson : Json.value -> MidiSmf.smf

  (* `toXml smf` converts `smf` into an MMA Standard MIDI File `Xml.document`. *)
  val toXml : MidiSmf.smf -> Xml.document

  (* `fromXml doc` reconstructs a `MidiSmf.smf` from a MIDI-XML `Xml.document`. *)
  val fromXml : Xml.document -> MidiSmf.smf

  (* `toPretty width smf` renders a human-readable tabular dump of `smf` with bar:beat:tick timestamps, note names, and GM instrument/controller labels. *)
  val toPretty : int -> MidiSmf.smf -> string
end
