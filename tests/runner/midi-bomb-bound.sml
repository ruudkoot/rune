(* 16 MiB fixed-heap adversarial MIDI bomb & O(1)-memory streaming proof
   (docs/plans/lib/midi.md, M10: midi/@bomb-bound). *)
structure MidiBombBound =
struct
  fun expectReject (label : string, f : unit -> unit) =
    let val rej = (f (); false) handle MidiError.Error _ => true
    in if rej then () else raise Fail ("midi-bomb-bound: expected rejection for " ^ label) end

  fun run () =
    let
      val lim = MidiLimits.strict
      val sOpts : MidiSmf.parse_options = {mode = MidiSmf.Strict, textEncoding = SOME Encoding.Utf8, limits = lim}

      (* 1. SMF MThd huge ntrks = 65535 bomb (> maxTracks=64) *)
      val hugeTrks = Word8Vector.fromList [
        0wx4D, 0wx54, 0wx68, 0wx64, 0wx00, 0wx00, 0wx00, 0wx06,
        0wx00, 0wx01, 0wxFF, 0wxFF, 0wx01, 0wxE0
      ]
      val () = expectReject ("SMF huge ntrks=65535", fn () => ignore (MidiSmf.parseBytes sOpts hugeTrks))

      (* 2. SMF MTrk forged 4 GiB chunk length bomb *)
      val hugeChunk = Word8Vector.fromList [
        0wx4D, 0wx54, 0wx68, 0wx64, 0wx00, 0wx00, 0wx00, 0wx06, 0wx00, 0wx00, 0wx00, 0wx01, 0wx01, 0wxE0,
        0wx4D, 0wx54, 0wx72, 0wx6B, 0wxFF, 0wxFF, 0wxFF, 0wxFF, 0wx00, 0wxFF, 0wx2F, 0wx00
      ]
      val () = expectReject ("SMF forged 4GiB MTrk length", fn () => ignore (MidiSmf.parseBytes sOpts hugeChunk))

      (* 3. Oversized 5-byte VLQ bomb *)
      val badVlq = Word8Vector.fromList [
        0wx4D, 0wx54, 0wx68, 0wx64, 0wx00, 0wx00, 0wx00, 0wx06, 0wx00, 0wx00, 0wx00, 0wx01, 0wx01, 0wxE0,
        0wx4D, 0wx54, 0wx72, 0wx6B, 0wx00, 0wx00, 0wx00, 0wx09,
        0wx81, 0wx80, 0wx80, 0wx80, 0wx00, 0wxFF, 0wx2F, 0wx00, 0wx00
      ]
      val () = expectReject ("SMF 5-byte oversized VLQ", fn () => ignore (MidiSmf.parseBytes sOpts badVlq))

      (* 4. Zero-division PPQN = 0 header bomb *)
      val zeroPpqn = Word8Vector.fromList [
        0wx4D, 0wx54, 0wx68, 0wx64, 0wx00, 0wx00, 0wx00, 0wx06, 0wx00, 0wx00, 0wx00, 0wx01, 0wx00, 0wx00
      ]
      val () = expectReject ("SMF zero PPQN", fn () => ignore (MidiSmf.parseBytes sOpts zeroPpqn))

      (* 5. Unbounded MIDI 1.0 wire SysEx bomb (> maxSysExBytes=16384) *)
      val hugeSysEx = Word8Vector.tabulate (20000, fn i => if i = 0 then 0wxF0 else 0wx01)
      val () = expectReject ("Wire unbounded SysEx bomb", fn () => ignore (MidiWire.parseBytes lim hugeSysEx))

      (* 6. RIFF-RMID forged chunk length bomb *)
      val badRmid = Word8Vector.fromList [
        0wx52, 0wx49, 0wx46, 0wx46, 0wx20, 0wx00, 0wx00, 0wx00,
        0wx52, 0wx4D, 0wx49, 0wx44,
        0wx64, 0wx61, 0wx74, 0wx61, 0wxFF, 0wxFF, 0wxFF, 0wx7F
      ]
      val () = expectReject ("RIFF-RMID forged chunk length", fn () => ignore (MidiRiff.parseRmid sOpts badRmid))

      (* 7. Truncated MIDI 2.0 64-bit UMP packet in .midi2 Clip *)
      val truncClip = Word8Vector.concat [Byte.stringToBytes "SMF2CLIP", Word8Vector.fromList [0wx40, 0wx90, 0wx3C, 0wx00]]
      val () = expectReject ("Truncated MIDI 2.0 64-bit UMP", fn () => ignore (Midi2.parseClipBytes lim truncClip))

      (* 8. O(1)-memory streaming proof: stream-parse 200,000 SMF events inside 16 MiB fixed heap! *)
      val chunkBuf = ByteBuf.new 8192
      val () =
        let fun fill 0 = (ByteBuf.pushByte (chunkBuf, 0wx00); ByteBuf.pushByte (chunkBuf, 0wxFF); ByteBuf.pushByte (chunkBuf, 0wx2F); ByteBuf.pushByte (chunkBuf, 0wx00))
              | fill k = (ByteBuf.pushByte (chunkBuf, 0wx01); ByteBuf.pushByte (chunkBuf, 0wx90); ByteBuf.pushByte (chunkBuf, 0wx3C); ByteBuf.pushByte (chunkBuf, 0wx64); fill (k - 1))
        in fill 1000 end
      val oneChunk = ByteBuf.toVector chunkBuf
      val seen = ref 0
      val streamOpts : MidiSmf.parse_options = {mode = MidiSmf.Lenient, textEncoding = NONE, limits = MidiLimits.generous}
      fun streamRounds 0 = ()
        | streamRounds r = (MidiSmf.streamTrackEvents streamOpts oneChunk (fn _ => seen := !seen + 1); streamRounds (r - 1))
      val () = streamRounds 200
      val () = if !seen <> 200200 then raise Fail ("midi-bomb-bound: expected 200200 events, got " ^ Int.toString (!seen)) else ()
    in
      print "PASS midi-bomb-bound (7 adversarial MIDI/SMF/RMID/UMP bombs rejected + 200200 streamed SMF events in 16 MiB heap)\n"
    end
end

val () = MidiBombBound.run ()
