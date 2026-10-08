#!/bin/bash
# build.sh -- build runespec-proto with MLton (niced; one build at a time).
# The VM's int and word are 63 bits: the engine needs the host's 64-bit types (MLton's default int is 32 bits).
cd "$(dirname "$0")" && ulimit -v 3000000 && nice -n 19 timeout 900 mlton -default-type int64 -default-type word64 -output runespec-proto runespec-proto.mlb
