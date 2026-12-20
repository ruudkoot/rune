(* 16 MiB fixed-heap adversarial MIDI bomb & O(1)-memory streaming proof
   (docs/plans/lib/midi.md, M10: midi/@bomb-bound). *)
structure MidiBombBound =
struct
  fun checkReject (label, f) =
    BombHarness.expectReject {
      name = label,
      run = f,
      isExpected = fn MidiError.Error _ => true | _ => false
    }

  fun run () =
    let
      val lim = MidiLimits.strict
      val sOpts : MidiSmf.parse_options = {mode = MidiSmf.Strict, textEncoding = SOME Encoding.Utf8, limits = lim}

      val hugeTrks = Word8Vector.fromList [
        0wx4D, 0wx54, 0wx68, 0wx64, 0wx00, 0wx00, 0wx00, 0wx06,
        0wx00, 0wx01, 0wxFF, 0wxFF, 0wx01, 0wxE0
      ]
      val hugeChunk = Word8Vector.fromList [
        0wx4D, 0wx54, 0wx68, 0wx64, 0wx00, 0wx00, 0wx00, 0wx06, 0wx00, 0wx00, 0wx00, 0wx01, 0wx01, 0wxE0,
        0wx4D, 0wx54, 0wx72, 0wx6B, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wx00, 0wxFF, 0wx2F, 0wx00
      ]
      val badVlq = Word8Vector.fromList [
        0wx4D, 0wx54, 0wx68, 0wx64, 0wx00, 0wx00, 0wx00, 0wx06, 0wx00, 0wx00, 0wx00, 0wx01, 0wx01, 0wxE0,
        0wx4D, 0wx54, 0wx72, 0wx6B, 0wx00, 0wx00, 0wx00, 0wx09,
        0wx81, 0wx80, 0wx80, 0wx80, 0wx00, 0wxFF, 0wx2F, 0wx00, 0wx00
      ]
      val zeroPpqn = Word8Vector.fromList [
        0wx4D, 0wx54, 0wx68, 0wx64, 0wx00, 0wx00, 0wx00, 0wx06, 0wx00, 0wx00, 0wx00, 0wx01, 0wx00, 0wx00
      ]
      val hugeSysEx = Word8Vector.tabulate (20000, fn i => if i = 0 then 0wxF0 else 0wx01)
      val badRmid = Word8Vector.fromList [
        0wx52, 0wx49, 0wx46, 0wx46, 0wx20, 0wx00, 0wx00, 0wx00,
        0wx52, 0wx4D, 0wx49, 0wx44,
        0wx64, 0wx61, 0wx74, 0wx61, 0wxFF, 0wxFF, 0wxFF, 0wx7F
      ]
      val truncClip = Word8Vector.concat [Byte.stringToBytes "SMF2CLIP", Word8Vector.fromList [0wx40, 0wx90, 0wx3C, 0wx00]]

      fun testStream () =
        let
          val chunkBuf = ByteBuf.new 8192
          fun fill 0 = (ByteBuf.pushByte (chunkBuf, 0wx00); ByteBuf.pushByte (chunkBuf, 0wxFF); ByteBuf.pushByte (chunkBuf, 0wx2F); ByteBuf.pushByte (chunkBuf, 0wx00))
            | fill k = (ByteBuf.pushByte (chunkBuf, 0wx01); ByteBuf.pushByte (chunkBuf, 0wx90); ByteBuf.pushByte (chunkBuf, 0wx3C); ByteBuf.pushByte (chunkBuf, 0wx64); fill (k - 1))
          val () = fill 1000
          val oneChunk = ByteBuf.toVector chunkBuf
          val seen = ref 0
          val streamOpts : MidiSmf.parse_options = {mode = MidiSmf.Lenient, textEncoding = NONE, limits = MidiLimits.generous}
          fun streamRounds 0 = ()
            | streamRounds r = (MidiSmf.streamTrackEvents streamOpts oneChunk (fn _ => seen := !seen + 1); streamRounds (r - 1))
          val () = streamRounds 200
        in
          !seen = 200200
        end
    in
      BombHarness.runSuite {
        suite = "midi-bomb-bound",
        checks = [
          ("smf-huge-ntrks", fn () => checkReject ("SMF huge ntrks=65535", fn () => MidiSmf.parseBytes sOpts hugeTrks)),
          ("smf-4gib-mtrk", fn () => checkReject ("SMF forged 4GiB MTrk length", fn () => MidiSmf.parseBytes sOpts hugeChunk)),
          ("smf-oversized-vlq", fn () => checkReject ("SMF 5-byte oversized VLQ", fn () => MidiSmf.parseBytes sOpts badVlq)),
          ("smf-zero-ppqn", fn () => checkReject ("SMF zero PPQN", fn () => MidiSmf.parseBytes sOpts zeroPpqn)),
          ("wire-sysex-bomb", fn () => checkReject ("Wire unbounded SysEx bomb", fn () => MidiWire.parseBytes lim hugeSysEx)),
          ("riff-rmid-bomb", fn () => checkReject ("RIFF-RMID forged chunk length", fn () => MidiRiff.parseRmid sOpts badRmid)),
          ("midi2-trunc-ump", fn () => checkReject ("Truncated MIDI 2.0 64-bit UMP", fn () => Midi2.parseClipBytes lim truncClip)),
          ("stream-200200-events", testStream)
        ]
      }
    end
end

val () = MidiBombBound.run ()
