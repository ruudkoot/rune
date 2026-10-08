#!/bin/bash
# build.sh -- build runespec-proto with MLton (niced; one build at a time)
cd "$(dirname "$0")" && nice -n 19 timeout 900 mlton -output runespec-proto runespec-proto.mlb
