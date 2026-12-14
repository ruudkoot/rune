(* Simulator validation report templates, preserved as presentation data,
   naming the commands that make their inputs now (bin/rune-measure
   validate2, validate-proto and pretenure, which replaced
   tools/heapsim/validate2.sh, validate-proto.sh and pretenure.sh). The
   closed-form tests' log, test2.log, has no such command: it was the
   retired tools/heapsim/test2.sh's, and make check-gcsim, which runs those
   tests now, writes none (sim-report3.sml). *)
structure MeasureValidationText =
struct
  val intro = "Made by `%s` from the outputs of the retired `tools/heapsim/test2.sh` (its log, `test2.log`), `bin/gcsim --trace T --check`, `bin/rune-measure validate2 T...` (the stock VM, --jit=off, with --gc-log) and `bin/rune-measure validate-proto T...` (a VM with a nursery) on census traces of format 2 (docs/census.md).\n"
  val closed = "\n## 1. Closed-form traces and identities (test2.log)\n\n%d checks, %d failures. `bin/heapsim-gen --pattern` writes traces whose every death and sample is placed; each model's answer is known beforehand. The identities hold gcsim to sim.c, an independent implementation, on gen.c's random traces in both bands.\n\n```\n%s\n```\n"
  val reading = "\n## 2. Reading the traces (gcsim --check)\n\ndeath.bin with the trace's sizes against the census's own live bytes at every sample: %d traces, %d with a mismatching sample.\n\n```\n%s\n```\n"
  val copying = "\n## 3. The copying model against the stock VM (bin/rune-measure validate2)\n\nVerdicts over %d rows: %s. ok = the lower band's collections and semispace equal the stock's and the stock's copied bytes lie in the band (half its width as slack); band = the stock between the bands; FAIL otherwise. The rows with collections:\n\n%s\n"
  val nursery = "\n## 4. The nursery against a VM with a nursery (bin/rune-measure validate-proto)\n\nThe VM (`--nursery N --gc-log`, promotion at the first survival, a full collection when old space has less room than the nursery holds) against gcsim's nursery and copying old space with the same policy (`--full appel`). Columns: minors, full collections, promoted bytes, dirty cards (summed over the minors; gcsim's cards_any counts stores only, so not comparable exactly). ok = minors and fulls equal the lower band's, promoted in the band; nepotism = promoted above the band (dead old objects keeping young ones alive, which the simulator cannot see); band = the VM's counts between the bands; the percentage is the VM's promoted bytes against the band's middle.\n\n```\ntrace N | VM: minors fulls promoted cards | lo: ... | hi: ... | vs middle | verdict\n%s\n```\n"
  val pretenure = "Made by `%s` from `bin/rune-measure pretenure LEARN APPLY` (gcsim): the survival of each site's objects through their first minor is learned on one run (or its first half, then applied to its second half), and the sites at or above X%% survival (and 64 KiB allocated) allocate straight into the old space. Sites are bytecode pcs: only runs of one program share them (the compiler: bootstrap, compile-sigs, compile-hello). saved = bytes a minor would have copied; garbage = pretenured bytes dead before the next minor (old-space garbage until a major).\n"
end
