# Rune: Standard ML '97 to bytecode compiler + portable C VM.
#
#   make hosts      install the Rune release that stage 0 starts from under
#                   ~/.local/rune-hosts; make fetches it itself when it is
#                   missing. HOSTS=all adds the SML systems Rune is also built
#                   and compared with (MLton, SML/NJ 110.99.9 in 64 and 32
#                   bits, SML/NJ 2026.2, Poly/ML, MLKit), HOSTS=mlton one of
#                   them: only make check-hosts needs them
#   make            build bin/rune (the self-hosted compiler), bin/runevm, bin/runevm-stack, and
#                   bin/runedoc, which the compiler compiles
#   make mlton|smlnj-legacy|smlnj32|smlnj-dev|polyml|mlkit   build the compiler with one of them
#                   (make hosts HOSTS=NAME installs it)
#   make host-builds  build the compiler with MLton and Poly/ML, which must
#                   build it (make hosts HOSTS="mlton polyml")
#   make vm         build bin/runevm (runtime/register, the register bytecode's VM) and bin/runevm-stack
#   make boot       bin/rune.rbc (the compiler compiled by the stage-0 image on
#                   runevm), the bin/rune-boot wrapper that runs it on runevm,
#                   and bin/rune -> it; bin/rune.stack.rbc is the stack bytecode of the same
#   make test       run the test suite with bin/rune
#   make quick      the level quick of the tests: a smoke test of under a
#                   minute, while editing (docs/testing.md, Levels)
#   make check-campaign  the level campaign: what a campaign's close and a
#                   pull request run, every test of the tags check and
#                   nightly but the hosts' and measure
#   make install    install rune, runevm, runevm-stack, runedoc and the basis library under PREFIX
#                   (/usr/local as root, ~/.local otherwise); as root nothing
#                   is built, so run `make` as yourself first
#   make uninstall  remove them again
#   make dist       write dist/rune-<version>-linux.tar.gz and
#                   dist/rune-<version>-windows.zip
#   make check-hosts  the hosts' tests (the level nightly less the
#                   campaign and measure): the suites of MLton and Poly/ML
#                   (tagged host:NAME), each
#                   host's build compiling and running the tests, the
#                   outside oracles, and cross/*, which verifies that the
#                   three builds emit byte-identical bytecode; each host's
#                   matrix with its report (matrix/report/HOST);
#                   HOSTS=mlton runs one suite, HOSTS=all those of SML/NJ
#                   and MLKit too, which build Rune no more; never part of
#                   make check
#   make check-positions  verify every instruction names a line that exists
#   make check-docs verify docs/language.md, tests and .def files are in sync
#   make test-basis run the Basis Library suite (tests/basis) with bin/rune
#   make perf-check verify the instruction and allocation budgets (tests/perf)
#   make test-stress  both suites with a collection before every GC_STRESS-th
#                   (101; Basis Library suite: GC_STRESS_BASIS-th, 1009) allocation:
#                   the interpreters with no nursery, the JIT with one of 4 KiB
#   make bootstrap  verify that the self-hosted compiler reproduces bin/rune.rbc
#   make check      the level milestone of the tests (docs/testing.md, Levels),
#                   with no host but the Rune release
#   make doctor     check that the tools Rune's own targets need are
#                   installed; SCOPE=all checks the hosts' too
#   make envcheck   report on the machine: CPU, instruction set, cores and
#                   neighbours, memory, disk and network (docs/envcheck.md);
#                   ENVCHECK=--slow for steadier figures, --commit-test to
#                   find how much memory can be used (it may be killed)
#   make matrix-quick  the Basis Library suite on Rune and on Rune's library
#                   compiled by each of the hosts (make hosts HOSTS=all; of
#                   the hosts' suites, never part of make check)
#   make matrix     matrix-quick and the suite on each host's own library
#   make windows    the VM for Windows with mingw-w64, 64-bit and 32-bit
#                   (docs/building.md); it and make test-windows are apart
#                   from every other target
#   make portability  the VM for a 32-bit x86 and for a big-endian 64-bit
#                   PowerPC; make test-portability runs both suites on them,
#                   the PowerPC one under qemu, and checks that an image of
#                   one is read by the others
#   make perf       the wall-clock times of tests/perf in the configurations of
#                   the matrix
#   make test-register-native  the native code `rune --native` makes, beside the
#                   program and in executables (docs/native.md); of the tag check: in the
#                   level campaign, and a part in make check
#   make test-register   the suites through runtime/register's first loop and the register
#                   bytecode (docs/bytecode.md); of the tag check: in the
#                   level campaign, and most of it in make check
#
# bin/rune is the compiler Rune ships: itself, on the VM. Stage 0
# (build/bootstrap/rune.rbc) is compiled by the first of the Rune release
# (v0.3), Poly/ML and MLton (scripts/boot-host.sh). The release compiles the
# current sources against the Basis it ships; that image runs on the
# release's runevm and emits this tree's bytecode. Poly/ML and MLton compile
# the same sources against their own Basis. bin/rune-bootstrap runs stage 0
# on bin/runevm and is what compiles bin/rune.rbc. The host builds
# bin/rune-mlton, bin/rune-smlnj-legacy, bin/rune-smlnj32, bin/rune-smlnj-dev,
# bin/rune-polyml and bin/rune-mlkit exist for stage 0, when that host is
# the one selected, and for the hosts' suites (make check-hosts), whose
# cross/* checks that all seven agree. Every target that runs the compiler
# uses $(RUNE), so `make test RUNE=bin/rune-mlton` runs the suite with
# MLton's build where MLton is installed (make hosts HOSTS=mlton); while
# iterating, make quick and bin/rune-test run --level milestone --changed.
# `make BOOTHOST=smlnj-legacy` builds stage 0 with that host;
# `make BOOTHOST=previous` takes the previous bin/rune.rbc for stage 0 when
# the instruction set has not changed since it was built.
#
# The SML systems are the releases scripts/fetch-hosts.sh installs under
# $(HOSTS_DIR), never ones the machine has on its PATH: MLTON, MLBUILD, SMLNJ,
# MLBUILD32, SMLNJ32, MLBUILD_DEV, SMLNJ_DEV, POLYC and MLKIT name their
# commands (MLKIT_LIB its library, which it is given as SML_LIB).
#
# The build and test targets check their own tools once before they first run
# (scripts/doctor.sh); `make DOCTOR=no ...` skips that.
#
# Recipes and test programs run in parallel on all available CPUs;
# `make JOBS=N ...` uses N instead.

SHELL   := /bin/sh
.DEFAULT_GOAL := all
ifndef JOBS
JOBS    := $(shell sh scripts/ncpus.sh)
endif
ifeq ($(MAKELEVEL),0)
MAKEFLAGS += -j$(JOBS)
endif
CC      ?= cc
CFLAGS  ?= -std=c17 -O2 -Wall -Wextra -pedantic
# Every C file of runtime/ names a header of another folder by its path from
# runtime/ (sys/sys.h, register/jit.h): the one include path of every build.
RT_INC  := -Iruntime
ROOT    := $(CURDIR)

# The compiler and VM the test targets run. Override to test another build:
# `make test RUNE=bin/rune-mlton`.
RUNE    ?= bin/rune
# $(RUNE) pinned to the stack bytecode, which the suites that run bin/runevm-stack
# need: the compiler makes the register bytecode of bin/runevm unless
# told otherwise. It is written whenever make reads this file, and renamed
# into place, since the steps of make check that run at once each read
# this file while the others' tests run it. Not when $(RUNE) is
# bin/rune-stack itself (RUNE=bin/rune-stack, which the matrix's runs of
# the stack bytecode set), which would make it run itself.
RUNE_STACK := bin/rune-stack
$(if $(filter $(abspath $(RUNE_STACK)),$(abspath $(RUNE))),,$(shell mkdir -p bin && printf '#!/bin/sh\nexec "%s" --target=stack "$$@"\n' '$(abspath $(RUNE))' > $(RUNE_STACK).$$$$ && chmod +x $(RUNE_STACK).$$$$ && mv -f $(RUNE_STACK).$$$$ $(RUNE_STACK)))
RUNEVM  ?= bin/runevm-stack
# The register VM with its JIT, which runs what $(RUNE) makes: the default for
# the suites of the libraries, the examples and the laws (the owner,
# 2026-10-09). The stack VM is what they are compared with: run a suite's
# script with RUNE=bin/rune-stack RUNEVM=bin/runevm-stack.
RUNEVM_REGISTER ?= bin/runevm
RUNEDOC ?= bin/runedoc

# The files of the programs the other SML systems build, from the plans
# committed beside their build files (docs/building.md, How a host gets its
# list): rune.plan is what `rune --plan rune.build` prints, and `make plans`
# prints them again after an edit of a build file, which scripts/gen-version.sh
# refuses to build past. Each list is without build/config.sml, which each
# program loads first, and the program's entry point, which is each system's own.
PLANS    := rune.plan runeisa.plan runeffi.plan
# the plans of the programs Rune alone builds, which no host reads: runedoc,
# rune-repl, rhc, rprolog, rscheme and rlisp (over which
# scripts/gen-version.sh --config works out their identities)
RUNE_ONLY_PLANS := runedoc.plan rune-repl.plan rhc.plan rprolog.plan rscheme.plan rlisp.plan
plan-sources = $(filter-out build/config.sml src/main/%,$(shell sh scripts/plan-files.sh $(1)))
SOURCES  := $(call plan-sources,rune.plan)
GEN_SML  := lib/compiler/backend/opcodes.sml lib/compiler/backend/prims.sml lib/compiler/backend/regcodes.sml
GEN_C    := runtime/isa.h runtime/stack/opcodes.h runtime/prims_table.h runtime/stack/interp_cases.h runtime/stack/interp_labels.h runtime/stack/ops.h runtime/register/regops.h runtime/register/reg_cases.h
SOURCES_DOC := $(call plan-sources,runedoc.plan)
SOURCES_REPL := $(call plan-sources,rune-repl.plan)
SOURCES_ISA := $(call plan-sources,runeisa.plan)
SOURCES_FFI := $(call plan-sources,runeffi.plan)
SOURCES_RHC := $(call plan-sources,rhc.plan)
SOURCES_RPROLOG := $(call plan-sources,rprolog.plan)
SOURCES_RSCHEME := $(call plan-sources,rscheme.plan)
SOURCES_RLISP := $(call plan-sources,rlisp.plan)
BUILDFILES := build/rune.mlb build/rune.cm build/polyml-build.sml build/rune-mlkit.mlb build/runeisa.mlb build/runeisa.cm build/runeisa-polyml-build.sml build/runeisa-mlkit.mlb build/runeffi.mlb build/runeffi.cm build/runeffi-polyml-build.sml build/runeffi-mlkit.mlb
VERSIONGEN := build/config.sml runtime/version.h lib/compiler/config.sml
BUILDGEN := $(BUILDFILES) $(VERSIONGEN)

# The core VM is ISO C99; what needs the operating system is in runtime/sys/sys.h and
# one of its implementations. `make SYS=none` builds without POSIX, and the
# library then reports ENOSYS for what it cannot do.
#
# A VM is the runtime, RT_SRCS and a system layer, with the dispatch loop and
# the command line on top (runtime/stack/interp.c, runtime/main.c). The runtime is also
# build/librune.a, which bin/runevm-stack and bin/runevm link; the other VMs
# compile the same list.
#
# Under MSYS2 the compiler of a MinGW environment (UCRT64, MINGW64,
# CLANG64) makes programs of Windows, so the VMs are built there as `make
# windows` builds them: with the system layer of Windows, mingw-w64's printf
# and the libraries of Windows that layer calls (docs/building.md, MSYS2).
MINGW   := $(if $(filter MINGW%,$(shell uname -s)),yes)
ifeq ($(MINGW),yes)
SYS     ?= win
CFLAGS  += -D__USE_MINGW_ANSI_STDIO=1
endif
SYS ?= posix
# what a VM links beside the runtime
VM_LIBS  = -lm $(if $(MINGW),$(WIN_LIBS),$(if $(filter posix,$(SYS)),-pthread)) $(FFI_LIBS)
# libffi is optional. Native flags never enter another target's compile.
# Cross builds use explicit target prefixes or deterministic ENOSYS stubs.
FFI ?= auto
FFI_PREFIX ?=
ifeq ($(filter $(FFI),auto yes no),)
$(error FFI must be auto, yes or no)
endif
FFI_FOUND := $(if $(FFI_PREFIX),$(if $(and $(wildcard $(FFI_PREFIX)/include/ffi.h),$(wildcard $(FFI_PREFIX)/lib/libffi.a)),yes),$(shell pkg-config --exists libffi 2>/dev/null && echo yes))
FFI_ENABLED := $(if $(filter no,$(FFI)),0,$(if $(filter none,$(SYS)),0,$(if $(filter yes,$(FFI_FOUND)),1,0)))
FFI_CONFIG_GOALS := $(if $(MAKECMDGOALS),$(filter-out hosts doctor envcheck clean gmp-dep gmp-dep-windows gmp-dep-portability gmp-dep-dist-native ffi-libffi ffi-sdl ffi-libffi-windows32 ffi-libffi-windows64 ffi-libffi-linux32 ffi-libffi-aarch64 ffi-libffi-ppc64 ffi-sdl-windows32 ffi-sdl-windows64 bin/rune-build bin/rune-build.bin,$(MAKECMDGOALS)),all)
ifneq ($(strip $(FFI_CONFIG_GOALS)),)
ifeq ($(FFI),yes)
ifneq ($(FFI_ENABLED),1)
$(error FFI=yes requires a complete FFI_PREFIX or libffi headers and pkg-config on this target)
endif
endif
endif
FFI_FLAGS := -DRUNE_FFI=$(FFI_ENABLED) $(if $(filter 1,$(FFI_ENABLED)),$(if $(FFI_PREFIX),-I$(FFI_PREFIX)/include,$(shell pkg-config --cflags libffi)))
FFI_LIBS := $(if $(filter 1,$(FFI_ENABLED)),$(if $(FFI_PREFIX),$(FFI_PREFIX)/lib/libffi.a,$(shell pkg-config --libs libffi)) $(if $(filter posix,$(SYS)),-ldl))
FFI_INPUTS := $(if $(and $(filter 1,$(FFI_ENABLED)),$(FFI_PREFIX)),$(wildcard $(FFI_PREFIX)/include/ffi.h $(FFI_PREFIX)/include/ffitarget.h $(FFI_PREFIX)/lib/libffi.a $(FFI_PREFIX)/rune-ffi-dependency.json))
build/librune/foreign.o bin/runevm bin/runevm-stack bin/runevm-asan bin/runevm-stack-asan: $(FFI_INPUTS)
RT_SRCS := runtime/callback.c runtime/foreign.c runtime/intinf.c runtime/files.c runtime/runtime.c runtime/heap.c runtime/gc/chunk.c runtime/gc/nursery.c runtime/gc/copy.c runtime/gc/minor.c runtime/gc/minor_many.c runtime/gc/mark_many.c runtime/gc/beside.c runtime/gc/collectors.c runtime/gc/los.c runtime/gc/mark.c runtime/gc/immix.c runtime/gc/segfit.c runtime/gc/compact.c runtime/gc/cycle.c runtime/gc/check.c runtime/gc/log.c runtime/gc/share.c runtime/gc/caf.c runtime/loader.c runtime/debug.c runtime/stack/isa_stack.c runtime/prims.c runtime/image.c runtime/topology.c runtime/sys/sysfs.c runtime/gc/fibers.c runtime/fiber.c runtime/world.c runtime/scheduler.c runtime/events.c runtime/monitor.c
# (runevm --copies is of the command-line VMs alone; operations that wait,
# and the threads that help with them, are of a native executable's runtime
# too, which starts none while its programs have one fiber alone)
IO_SRCS         := runtime/io.c runtime/timer.c runtime/sys/io_$(SYS).c $(if $(filter posix,$(SYS)),runtime/sys/io_uring.c)
WIN_IO_SRCS     := runtime/io.c runtime/timer.c runtime/sys/io_win.c
COPIES_SRCS     := runtime/copies.c runtime/sys/threads_$(SYS).c $(IO_SRCS)
WIN_COPIES_SRCS := runtime/copies.c runtime/sys/threads_win.c $(WIN_IO_SRCS)
# (the system layer where a tool or a test links nothing else of the runtime:
# with its threads, since a command begins with the signals of one)
SYS_ALONE       := runtime/sys/sys_$(SYS).c runtime/sys/threads_$(SYS).c
SYS_ALONE_LIBS   = $(if $(MINGW),$(WIN_LIBS),$(if $(filter posix,$(SYS)),-pthread))
VM_SRCS := runtime/main.c runtime/stack/interp.c $(COPIES_SRCS) $(RT_SRCS) runtime/sys/sys_$(SYS).c
VM_HDRS := runtime/address_prim.h runtime/callback.h runtime/copies.h runtime/fiber.h runtime/parking.h runtime/world.h runtime/scheduler.h runtime/events.h runtime/io_ops.h runtime/io_backend.h runtime/timer.h runtime/foreign.h runtime/foreign_prim.h runtime/intinf.h runtime/vm.h runtime/frames_array.inc runtime/value.h runtime/gc/gc.h runtime/gc/minor_body.h runtime/gc/collectors.h runtime/gc/together.h runtime/native/native_offsets.h runtime/stack/loop.h runtime/topology.h runtime/sys/sys.h runtime/sys/posix.h runtime/sys/io_posix.h runtime/sys/sys_win.h runtime/sys/table.h runtime/sys/glibc_floor.h runtime/version.h $(GEN_C)
# The headers of what compiles no more than a part of the runtime: VM_HDRS
# but the version, which scripts/gen-version.sh writes at every commit and
# only runtime/main.c and runtime/prims.c include, so that a new commit
# recompiles prims.o of the runtime's objects and no other (the testing-time
# roadmap's defect 21). A VM, which compiles main.c, still depends on it.
RT_HDRS := $(filter-out runtime/version.h,$(VM_HDRS))
RT_OBJS := $(patsubst runtime/%.c,build/librune/%.o,$(RT_SRCS) runtime/sys/sys_$(SYS).c)
AR      ?= ar

# The build tool follows the bootstrap compiler (scripts/boot-host.sh): the
# Rune release, then Poly/ML, then MLton. The release compiles these sources
# against the Basis it ships and runs the image on the release's runevm, so
# this tree's runevm and its GMP configuration are not required. Poly/ML and
# MLton produce a native executable. A BOOTHOST outside those three still
# builds the tool with that order.
BUILDER_LIB_SRCS := lib/collections/char_buf_sig.sml lib/collections/char_buf.sml \
                    lib/collections/list_sort_sig.sml lib/collections/list_sort.sml \
                    lib/unicode/utf8_sig.sml lib/unicode/utf8.sml lib/unicode/ascii_sig.sml lib/unicode/ascii.sml \
                    lib/unicode/unicode_util.sml lib/unicode/width_data.sml lib/unicode/display_width_sig.sml lib/unicode/display_width.sml \
                    lib/unicode/code_point_data_sig.sml lib/unicode/code_point_data.sml lib/unicode/code_point_sig.sml lib/unicode/code_point.sml \
                    lib/pretty/pretty_sig.sml lib/pretty/pretty.sml \
                    lib/binary/binary_sig.sml lib/binary/binary.sml lib/binary/binary_float_sig.sml lib/binary/binary_float.sml \
                    lib/binary/byte_buf_sig.sml lib/binary/byte_buf.sml \
                    lib/source/source_pos_sig.sml lib/source/source_pos.sml \
                    lib/io/byte_source_sig.sml lib/io/byte_source.sml lib/io/byte_sink_sig.sml lib/io/byte_sink.sml \
                    lib/io/file_io_sig.sml lib/io/file_io.sml lib/io/pull_buf_sig.sml lib/io/pull_buf.sml \
                    lib/json/json_pos_sig.sml lib/json/json_pos.sml lib/json/json_config_sig.sml lib/json/json_config.sml \
                    lib/json/json_util.sml lib/json/json_lexer.sml lib/json/json_stream_sig.sml lib/json/json_stream.sml \
                    lib/json/json_sig.sml lib/json/json.sml \
                    lib/digest/digest_sig.sml lib/digest/sha256.sml lib/binary/hex_sig.sml lib/binary/hex.sml \
                    lib/checksum/checksum_sig.sml lib/checksum/crc32_sig.sml lib/checksum/crc32.sml
BUILDER_MODEL_SRCS := tools/builder/common.sml tools/builder/options.sml tools/builder/runtime-inputs.sml \
                    tools/builder/gmp-config.sml tools/builder/runtime-record.sml tools/builder/cross-vm.sml \
                    tools/builder/formats.sml tools/builder/archive.sml tools/builder/dist.sml tools/builder/vscode.sml \
                    tools/builder/gmp-build.sml tools/builder/ffi-deps.sml tools/builder/relink.sml tools/builder/package-runtime.sml \
                    tools/builder/setup-mlton.sml tools/builder/eval-delta.sml
BUILDER_RUNE_HOST_SRCS := $(BUILDER_LIB_SRCS) tools/builder/io.sig tools/builder/rune-io.sml $(BUILDER_MODEL_SRCS) tools/builder/main.sml tools/builder/run.sml
BUILDER_POLY_SRCS := $(BUILDER_LIB_SRCS) tools/builder/io.sig tools/builder/polyml-io.sml $(BUILDER_MODEL_SRCS) tools/builder/main.sml
BUILDER_NATIVE_SRCS := $(BUILDER_LIB_SRCS) tools/builder/io.sig tools/builder/native-io.sml $(BUILDER_MODEL_SRCS) tools/builder/main.sml tools/builder/run.sml
build/bootstrap/rune-build.rbc: $(BUILDER_RUNE_HOST_SRCS) | build/.doctor-rune
	@mkdir -p build/bootstrap
	$(RUNE_RELEASE)/bin/rune -o $@ $(BUILDER_RUNE_HOST_SRCS)
bin/rune-build.polyml.bin: $(BUILDER_POLY_SRCS) | build/.doctor-polyml
	@mkdir -p bin build/bootstrap
	{ for f in $(BUILDER_POLY_SRCS); do printf 'use "%s";\n' "$(CURDIR)/$$f"; done; printf '%s\n' 'fun main () = BuildMain.run ()'; } > build/bootstrap/rune-build-polyml.sml
	$(POLYC) -o $@ build/bootstrap/rune-build-polyml.sml
bin/rune-build.bin: $(BUILDER_NATIVE_SRCS) tools/builder/native.mlb | build/.doctor-mlton
	@mkdir -p bin
	$(MLTON) -output $@ tools/builder/native.mlb
bin/rune-build: build/bootstrap/boot.host build/bootstrap/release $(BUILDER_RUNE_HOST_SRCS) $(BUILDER_POLY_SRCS) $(BUILDER_NATIVE_SRCS) tools/builder/native.mlb Makefile
	@mkdir -p bin
	set -e; \
	host=$$(cat build/bootstrap/boot.host); \
	case "$$host" in rune|polyml|mlton) ;; *) host=$$(unset BOOTHOST; BOOTHOST_NOFETCH='$(strip $(DRY_MAKE))' sh scripts/boot-host.sh --select) ;; esac; \
	if [ "$$host" = rune ]; then \
	  $(MAKE) build/bootstrap/rune-build.rbc; \
	  vm='$(RUNE_RELEASE)/bin/runevm'; \
	  [ -x "$$vm" ]; \
	  printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_BUILD_ROOT:-}" ]; then RUNE_BUILD_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_BUILD_ROOT; fi\nexec "%s" --heap-size $(RUNE_HEAP) "$$d/../build/bootstrap/rune-build.rbc" "$$@"\n' "$$vm" > $@; \
	elif [ "$$host" = polyml ]; then \
	  $(MAKE) bin/rune-build.polyml.bin; \
	  printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_BUILD_ROOT:-}" ]; then RUNE_BUILD_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_BUILD_ROOT; fi\nexec "$$d/rune-build.polyml.bin" -H $(POLYML_HEAP) "$$@"\n' > $@; \
	else \
	  $(MAKE) bin/rune-build.bin; \
	  printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_BUILD_ROOT:-}" ]; then RUNE_BUILD_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_BUILD_ROOT; fi\nexec "$$d/rune-build.bin" "$$@"\n' > $@; \
	fi
	chmod +x $@

# Optional arithmetic is linked ahead of the GMP-free archive. Stack/native
# programs keep the archive's SML-only implementation and the same primitives.
GMP ?= auto
GMP_PREFIX ?=
GMP_KEY := $(shell printf '%s\n' '$(GMP)' '$(GMP_PREFIX)' '$(CC)' '$(CFLAGS)' | cksum | cut -d' ' -f1)
GMP_DIR := build/gmp/$(GMP_KEY)
$(GMP_DIR)/config.mk: bin/rune-build $(if $(GMP_PREFIX),$(wildcard $(GMP_PREFIX)/include/gmp.h $(GMP_PREFIX)/lib/libgmp.a $(GMP_PREFIX)/rune-gmp.json))
	bin/rune-build configure-gmp --mode '$(GMP)' --prefix '$(GMP_PREFIX)' --cc '$(CC)' --cflags '$(CFLAGS)' --out $(GMP_DIR)
# Pre-host provisioning and the independent native tool cannot depend on
# target configuration. Explicit dependency provisioning likewise precedes it.
GMP_CONFIG_GOALS := $(if $(MAKECMDGOALS),$(filter-out hosts doctor envcheck clean gmp-dep gmp-dep-windows gmp-dep-portability gmp-dep-dist-native ffi-libffi ffi-sdl ffi-libffi-windows32 ffi-libffi-windows64 ffi-libffi-linux32 ffi-libffi-aarch64 ffi-libffi-ppc64 ffi-sdl-windows32 ffi-sdl-windows64 bin/rune-build bin/rune-build.bin bin/rune-build.polyml.bin build/bootstrap/boot.host build/bootstrap/release build/bootstrap/rune-host.rbc build/bootstrap/rune-build.rbc bin/rune-stage0 build/bootstrap/rune.rbc,$(MAKECMDGOALS)),all)
ifneq ($(strip $(GMP_CONFIG_GOALS)),)
include $(GMP_DIR)/config.mk
endif
GMP_FLAGS = $(GMP_CPPFLAGS) -include $(GMP_DIR)/config.h
.PHONY: gmp-force gmp-dep
gmp-force:
# Remade by every make, and the runner starts several at once in one tree:
# each writes a temporary file of its own (the shell's PID; one recipe line,
# so one shell) and renames it over the old one only where it differs.
build/gmp/selected: gmp-force
	@mkdir -p build/gmp
	@t=$@.tmp.$$$$; printf '%s\n' '$(GMP_KEY)' > $$t && { cmp -s $$t $@ && rm -f $$t || mv -f $$t $@; }
gmp-dep: bin/rune-build
	bin/rune-build build-gmp $(if $(filter x86_64 i686 i386,$(shell uname -m)),--enable-fat) --with-pic --jobs $(JOBS)
$(GMP_DIR)/intinf.o: runtime/intinf.c $(RT_HDRS) $(GMP_DIR)/config.mk
	$(CC) $(CFLAGS) $(RT_INC) $(GMP_FLAGS) -c -o $@ runtime/intinf.c

# Where the Rune release and the host SML systems are (`make hosts`).
HOSTS_DIR ?= $(or $(RUNE_HOSTS),$(HOME)/.local/rune-hosts)
# The Rune release that stage 0 starts from: scripts/fetch-hosts.sh's pin,
# unless RUNE_BOOT_VERSION names another. It is run by its versioned
# directory, never by the link $(HOSTS_DIR)/rune, so that trees of
# different pins build side by side on one machine (docs/building.md,
# Bootstrapping).
ifeq ($(origin RUNE_BOOT_VERSION),undefined)
RUNE_BOOT_VERSION := $(shell sed -n 's/^RUNE_BOOT_VERSION=$${RUNE_BOOT_VERSION:-\(.*\)}$$/\1/p' scripts/fetch-hosts.sh)
endif
export RUNE_BOOT_VERSION
RUNE_RELEASE := $(HOSTS_DIR)/rune-$(RUNE_BOOT_VERSION)
MLTON     ?= $(HOSTS_DIR)/mlton/bin/mlton
MLBUILD   ?= $(HOSTS_DIR)/smlnj-legacy/bin/ml-build
SMLNJ     ?= $(HOSTS_DIR)/smlnj-legacy/bin/sml
MLBUILD32 ?= $(HOSTS_DIR)/smlnj32/bin/ml-build
SMLNJ32   ?= $(HOSTS_DIR)/smlnj32/bin/sml
MLBUILD_DEV ?= $(HOSTS_DIR)/smlnj-dev/bin/ml-build
SMLNJ_DEV ?= $(HOSTS_DIR)/smlnj-dev/bin/sml
POLYC     ?= $(HOSTS_DIR)/polyml/bin/polyc
MLKIT     ?= $(HOSTS_DIR)/mlkit/bin/mlkit
MLKIT_LIB ?= $(HOSTS_DIR)/mlkit/lib/mlkit
export RUNE_HOSTS := $(HOSTS_DIR)
export MLTON SMLNJ SMLNJ32 SMLNJ_DEV POLYC MLKIT MLKIT_LIB
# What the tests compare must not depend on colour forced from outside
# (docs/diagnostics.md).
unexport FORCE_COLOR CLICOLOR_FORCE

# Sources of the compiler as compiled by itself, the host build that compiles
# stage 1, and the initial semispace of the VM that bin/rune runs on. The heap
# grows on demand; this only sets how much is mapped up front (measured: 32 MiB
# to 256 MiB are within 3% of each other on the bootstrap, and the smaller
# sizes keep the resident set of JOBS parallel compilers down).
BOOT_SRCS := build/config.sml $(SOURCES) src/main/rune-hooks.sml src/main/rune-main.sml
# Empty unless the user names one. scripts/boot-host.sh then picks the
# first of the Rune release, Poly/ML and MLton.
BOOTHOST ?=
# n, q or t for a make -n, -q or -t, read from MAKEFLAGS while this file is
# parsed: such a make still remakes the makefiles it includes, and so
# bin/rune-build and the selection of build/bootstrap/boot.host, with those
# options taken out of the MAKEFLAGS of their recipes. The selection then
# fetches nothing into RUNE_HOSTS (scripts/boot-host.sh, BOOTHOST_NOFETCH).
DRY_MAKE := $(foreach o,n q t,$(findstring $(o),$(firstword -$(MAKEFLAGS))))
# What compiles the compiler that ships:
# the stage-0 image, on bin/runevm. The release, Poly/ML and MLton each
# compile these sources against their own Basis, and the result emits this
# tree's bytecode.
BOOTSTRAP_RUNE := bin/rune-bootstrap
RUNE_HEAP ?= 67108864
# what every rune wrapper does first: `rune -i ARGS` is the REPL beside it,
# bin/rune-repl (docs/repl.md), with ARGS
RUNE_I = [ "$$1" = -i ] && shift && exec "$$d/rune-repl" "$$@"\n

.PHONY: check-docs-generated test-mutants test-compiler-mutants guard guard-vms guard-weekly test-cache-mutants test-rhc-mutants test-cache-random isa check-isa codecs check-codecs test-ir check-levels check-units test-incremental test-layers test-deps test-dynamic test-build test-install test-dist check-reproducible test-serve basis-cache repl test-repl test-terminal test-diagnostics test-repl-protocol kernel test-kernel dap test-dap test-register test-register-jit test-register-asan vm-census test-census test-gc heapsim check-heapsim check-gcsim check-layouts gcbench check-gcbench templates check-templates mlkit windows test-windows portability test-portability docs test-doc test-lib test-lib-hosts test-laws all mlton smlnj-legacy smlnj32 smlnj-dev polyml host-builds runedoc vm vm-asan gen test test-all check-cross check-positions check-docs boot bootstrap check check-tools quick check-units-steps test-steps test-heap-steps test-register-jit-steps clean doctor envcheck test-basis perf-check test-stress hosts matrix-quick matrix perf install uninstall dist test-int64 test-laws-hosts check-hs98 hs-manifest

all: vm boot runedoc runeffi basis-cache

# A library's index, what each of its files provides and requires, is no
# file: every compile derives it from the library's build file and its
# sources, and keeps it in its store (LibraryIndex; docs/build.md).
# the libraries of docs/plans/repl.md (The libraries)
# what fibers do together, each documented over the others
CONCURRENT_LIBS := concurrent/lock concurrent/channel concurrent/task concurrent/sync concurrent/scope concurrent/actor concurrent/polyml concurrent/stm
REPL_LIBS := collections binary source checksum io suffix unicode encoding idna uri entities random json json/path yaml toml ini sexpr asn1 asn1/xer asn1/jer sgml terminal digest crypto pki tls quic http jsonrpc dap pretty pretty/repl markdown markdown/frontmatter xml regex xlink xinclude xdm xpath xsd relaxng xquery xslt xproc compress archive zip arj lha 7z tar xmldsig formula opc ooxml odf/package odf mathml mathml/draw mathml/eval rdf rdf/http rdf/sqlite riff ogg midi midi/net audio wav flac binfmt binfmt/obj x64 aarch64 native link color geom2d geom3d math/float css icc exif image png jpeg tiff opentype font draw svg svg/draw pdf pdf/draw pdf/xmp calendar viz plot calendar/plot graphviz finance logic/rewrite logic/sat logic rational math/algebra math/data math/nt math/realinf math/poly math/padic math/linalg math/group math/nf math/ncalg math/rep math/lie math/commalg math/funfield math/topology math/polytope math/scheme math/csa math/curve math/modform math/lfun math/comb math/code math/interp math/diffeq math/pde math/opt math/opt/io math/cpsat math/cpsat/io math/routing math/routing/io math/combopt math/combopt/io compat/pari compat/pari/plot compat/magma/group compat/magma/alg compat/magma/rep compat/magma/lie compat/magma/commalg compat/magma/fields compat/magma/geom compat/magma/arith compat/magma/discrete compat/magma compat/nag/base compat/nag/core compat/nag/linalg compat/nag/sparsefft compat/nag/interp compat/nag/diffeq compat/nag/pde compat/nag/opt compat/nag/stats compat/nag/finance compat/nag compat/ortools/base compat/ortools/lp compat/ortools/sat compat/ortools/flatzinc compat/ortools/mathopt compat/ortools/routing compat/ortools/combopt compat/ortools tensor tensor/io tensor/image tensor/audio tensor/relation tensor/realinf sparse/exact sparse sparse/io sparse/plot autograd fft fft/autograd fft/plot nn nn/onnx nn/llm nn/whisper ml ml/io ml/relation ml/plot stats/core stats/multivar stats stats/relation stats/io stats/plot bdd simplex fd graph graph/exact graph/sparse dot dot/graph dot/viz graphio graphio/viz sqlite csv protobuf relation cube concurrent/lock concurrent/channel concurrent/task concurrent/sync concurrent/scope concurrent/actor concurrent/polyml concurrent/stm zmtp jupyter lsp language/c language/cpp language/haskell language/prolog language/scheme language/lisp ffi/model ffi/marshal ffi/runtime ffi/win32/common net/addr net net/sim html astro astro/io astro/ephem astro/healpix astro/plot astro/relation bio bio/io bio/plot bio/graph bio/relation chem chem/io chem/draw gis gis/io gis/sqlite gis/raster gis/viz gis/geoip gis/network gis/network/io nlp nlp/tokenizers nlp/morph nlp/speech nlp/draw nlp/relation mesh mesh/csg mesh/geom mesh/io mesh/draw units units/tensor units/realinf units/relation units/plot
DOCS_DEDICATED_LIBS := random rational bdd simplex fd logic/rewrite logic/sat graph/exact graph/sparse language/c language/cpp language/haskell language/prolog language/scheme language/lisp ffi/model ffi/marshal ffi/runtime ffi/win32/common net/addr net net/sim rdf/http rdf/sqlite midi/net json/path asn1/xer asn1/jer pretty/repl markdown/frontmatter odf/package svg/draw pdf/draw pdf/xmp mathml/draw mathml/eval math/algebra math/data math/nt math/float math/realinf math/poly math/padic math/linalg math/group math/nf math/ncalg math/rep math/lie math/commalg math/funfield math/topology math/polytope math/scheme math/csa math/curve math/modform math/lfun math/comb math/code math/interp math/diffeq math/pde math/opt math/opt/io math/cpsat math/cpsat/io math/routing math/routing/io math/combopt math/combopt/io compat/pari compat/pari/plot compat/magma/group compat/magma/alg compat/magma/rep compat/magma/lie compat/magma/commalg compat/magma/fields compat/magma/geom compat/magma/arith compat/magma/discrete compat/magma compat/nag/base compat/nag/core compat/nag/linalg compat/nag/sparsefft compat/nag/interp compat/nag/diffeq compat/nag/pde compat/nag/opt compat/nag/stats compat/nag/finance compat/nag compat/ortools/base compat/ortools/lp compat/ortools/sat compat/ortools/flatzinc compat/ortools/mathopt compat/ortools/routing compat/ortools/combopt compat/ortools calendar/plot dot/graph dot/viz graphio/viz binfmt/obj tensor/io tensor/image tensor/audio tensor/relation tensor/realinf sparse/exact sparse/io sparse/plot fft/autograd fft/plot nn/onnx nn/llm nn/whisper ml/io ml/relation ml/plot stats/core stats/multivar stats/relation stats/io stats/plot astro/io astro/ephem astro/healpix astro/plot astro/relation bio/io bio/plot bio/graph bio/relation chem/io chem/draw gis/io gis/sqlite gis/raster gis/viz gis/geoip gis/network gis/network/io nlp/tokenizers nlp/morph nlp/speech nlp/draw nlp/relation mesh/csg mesh/geom mesh/io mesh/draw units/tensor units/realinf units/relation units/plot $(CONCURRENT_LIBS)
DOC_LIBS := $(filter-out $(DOCS_DEDICATED_LIBS),$(REPL_LIBS)) compiler
ARTIFACT_LIBS := viz plot calendar/plot graphviz gis/viz nlp/draw mesh/draw

# A compile in build mode (--build) leaves its output as it was, and so its
# time, when nothing it rests on changed (UnitMemo, up to date) or it writes
# the same bytes: make, and bin/rune-test --no-build, which asks make with
# FORCE taken as old, would call the output older than $(RUNE) for good. So
# each rule of one touches its output after it, which then has the time of
# the make that made it.

# The migrator of build files (docs/build.md, Migrating a tree): a friend of
# the compiler's library, whose readers of build files and sources it uses.
bin/rune-migrate.rbc: $(RUNE) tools/migrate/migrate.build FORCE
	$(RUNE) --build tools/migrate/migrate.build -o $@
	touch $@
bin/rune-migrate: bin/rune-migrate.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" --heap-size $(RUNE_HEAP) "$$d/rune-migrate.rbc" "$$@"\n' > $@
	chmod +x $@

# Compiler ownership audit and interleaved-session acceptance.
.PHONY: test-compiler-state
bin/rune-compiler-state-audit.rbc: $(RUNE) tools/compiler/state-audit.build FORCE
	$(RUNE) --build tools/compiler/state-audit.build -o $@
	touch $@
bin/rune-compiler-state-audit: bin/rune-compiler-state-audit.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" "$$d/rune-compiler-state-audit.rbc" "$$@"\n' > $@
	chmod +x $@
bin/rune-compiler-state-model.rbc: $(RUNE) lib/compiler/util/stamp_table.sml lib/compiler/state_sig.sml lib/compiler/state.sml tests/lib/compiler/state.sml FORCE
	$(RUNE) --library collections --library test/unit lib/compiler/util/stamp_table.sml lib/compiler/state_sig.sml lib/compiler/state.sml tests/lib/compiler/state.sml -o $@
bin/rune-compiler-state-duplicate.rbc: $(RUNE) lib/compiler/util/stamp_table.sml lib/compiler/state_sig.sml lib/compiler/state.sml tests/compiler/state-duplicate.sml FORCE
	$(RUNE) --library collections lib/compiler/util/stamp_table.sml lib/compiler/state_sig.sml lib/compiler/state.sml tests/compiler/state-duplicate.sml -o $@
bin/rune-compiler-state-tests.rbc: $(RUNE) tests/compiler/state-tests.build FORCE
	$(RUNE) --build tests/compiler/state-tests.build -o $@
	touch $@
# the store of units alone, with a client of its own and no compiler (the build-system roadmap's M6), and its
# policy, with the settings it reads and no UnitCache (the haskell98 roadmap's M20)
STORE_TEST_SRCS := lib/compiler/util/stamp_table.sml lib/compiler/state_sig.sml lib/compiler/state.sml \
                   lib/compiler/util/pickle.sml lib/compiler/driver/unitstore.sml lib/compiler/settings.sml \
                   lib/compiler/driver/storepolicy.sml tests/lib/compiler/store.sml
bin/rune-compiler-store-tests.rbc: $(RUNE) $(STORE_TEST_SRCS) FORCE
	$(RUNE) --library collections --library test/unit $(STORE_TEST_SRCS) -o $@
# the syntax's node ids, the elaborator's witnesses and SourceTy (the linting roadmap's M11)
bin/rune-compiler-witness-tests.rbc: $(RUNE) tests/compiler/witness-tests.build FORCE
	$(RUNE) --build tests/compiler/witness-tests.build -o $@
	touch $@
# the verifier of the native back end (the ir-and-optimization roadmap's M18)
bin/rune-native-verify-tests.rbc: $(RUNE) tests/compiler/native-verify.build FORCE
	$(RUNE) --build tests/compiler/native-verify.build -o $@
	touch $@
# Its programs are tests of the runner now (tests/runner/main.sml), which makes
# what they need: this target is their alias, for one release.
test-compiler-state: bin/rune-test
	$(RUNE_TEST) --tier test-compiler-state

# Frontend baselines and edit traces for the language-server roadmap.
.PHONY: lsp-bench test-lsp-bench
lsp-bench: bin/rune-lsp-bench
bin/rune-lsp-bench.rbc: $(RUNE) tools/lsp/bench.build FORCE
	$(RUNE) --build tools/lsp/bench.build -o $@
	touch $@
bin/rune-lsp-bench: bin/rune-lsp-bench.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" "$$d/rune-lsp-bench.rbc" "$$@"\n' > $@
	chmod +x $@
bin/rune-lsp-bench-tests.rbc: $(RUNE) tests/runner/sh.sml tests/lsp/bench-tests.sml FORCE
	$(RUNE) --library test/runner --library json tests/runner/sh.sml tests/lsp/bench-tests.sml -o $@
test-lsp-bench: bin/rune-test
	$(RUNE_TEST) --tier test-lsp-bench

bin/rune-lsp-protocol.rbc: $(RUNE) tools/lsp/protocol-gen.sml FORCE
	$(RUNE) --library json --library binary --library digest tools/lsp/protocol-gen.sml -o $@
bin/rune-lsp-protocol: bin/rune-lsp-protocol.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" "$$d/rune-lsp-protocol.rbc" "$$@"\n' > $@
	chmod +x $@
.PHONY: lsp-protocol check-lsp-protocol
lsp-protocol: bin/rune-lsp-protocol
	bin/rune-lsp-protocol
check-lsp-protocol: bin/rune-lsp-protocol
	bin/rune-lsp-protocol --check

.PHONY: lsp
lsp: bin/runelsp
bin/runelsp.rbc: $(RUNE) runelsp.build FORCE | check-lsp-protocol
	$(RUNE) --build runelsp.build -o $@
	touch $@
bin/runelsp: bin/runelsp.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" "$$d/runelsp.rbc" --lib "$$d/../lib" "$$@"\n' > $@
	chmod +x $@
bin/rune-lsp-wire-tests.rbc: $(RUNE) tests/runner/sh.sml tests/lsp/protocol-tests.sml FORCE
	$(RUNE) --library test/runner --library json tests/runner/sh.sml tests/lsp/protocol-tests.sml -o $@
bin/rune-lsp-tests.rbc: $(RUNE) tests/lib/lsp/protocol.sml FORCE
	$(RUNE) --library test/unit --library random --library lsp --library jsonrpc --library json tests/lib/lsp/protocol.sml -o $@
.PHONY: test-lsp test-lsp-protocol test-lsp-documents test-lsp-workspace test-lsp-syntax test-lsp-analysis test-lsp-worker
LSP_WORKER_TEST_SRCS := src/lsp/documents.sml src/lsp/sync.sml src/lsp/workspace.sml src/lsp/worker-wire.sml src/lsp/worker-model.sml src/lsp/worker-process.sml
bin/rune-lsp-analysis-worker.rbc: $(RUNE) tests/lsp/worker.build FORCE
	$(RUNE) --build tests/lsp/worker.build -o $@
	touch $@
bin/rune-lsp-worker-analysis-tests.rbc: $(RUNE) $(LSP_WORKER_TEST_SRCS) src/lsp/projects.sml tests/lsp/worker-analysis-tests.sml FORCE
	$(RUNE) --library test/unit --library compiler --library lsp --library collections --library json --library unicode --library jsonrpc $(LSP_WORKER_TEST_SRCS) src/lsp/projects.sml tests/lsp/worker-analysis-tests.sml -o $@
bin/rune-lsp-jobs-tests.rbc: $(RUNE) $(LSP_WORKER_TEST_SRCS) src/lsp/jobs.sml tests/lsp/jobs-tests.sml FORCE
	$(RUNE) --library test/unit --library compiler --library lsp --library collections --library json --library unicode --library jsonrpc $(LSP_WORKER_TEST_SRCS) src/lsp/jobs.sml tests/lsp/jobs-tests.sml -o $@
bin/rune-lsp-semantic-tests.rbc: $(RUNE) tests/lsp/client.sml tests/lsp/semantic-protocol-tests.sml FORCE
	$(RUNE) --library test/unit --library json --library lsp tests/lsp/client.sml tests/lsp/semantic-protocol-tests.sml -o $@
bin/rune-lsp-worker-wire-tests.rbc: $(RUNE) src/lsp/worker-wire.sml tests/lsp/worker-wire-tests.sml FORCE
	$(RUNE) --library test/unit --library lsp --library json --library jsonrpc src/lsp/worker-wire.sml tests/lsp/worker-wire-tests.sml -o $@
bin/rune-lsp-worker-echo.rbc: $(RUNE) src/lsp/worker-wire.sml tests/lsp/worker-echo.sml FORCE
	$(RUNE) --library lsp --library json --library jsonrpc src/lsp/worker-wire.sml tests/lsp/worker-echo.sml -o $@
bin/rune-lsp-worker-process-tests.rbc: $(RUNE) src/lsp/worker-wire.sml src/lsp/worker-process.sml tests/lsp/worker-process-tests.sml FORCE
	$(RUNE) --library test/unit --library lsp --library collections --library json --library jsonrpc src/lsp/worker-wire.sml src/lsp/worker-process.sml tests/lsp/worker-process-tests.sml -o $@
test-lsp-worker: bin/rune-test
	$(RUNE_TEST) --tier test-lsp-worker
bin/rune-compiler-analysis-tests.rbc: $(RUNE) tests/lib/compiler/analysis.sml FORCE
	$(RUNE) --library test/unit --library compiler tests/lib/compiler/analysis.sml -o $@
test-lsp-analysis: bin/rune-test
	$(RUNE_TEST) --tier test-lsp-analysis
bin/rune-lsp-syntax-bench.rbc: $(RUNE) tools/lsp/syntax-bench.build tools/lsp/syntax-bench.sml src/main/lsp-syntax-bench-main.sml $(wildcard lib/compiler/syntax/*.sml) FORCE
	$(RUNE) --build tools/lsp/syntax-bench.build -o $@
	touch $@
bin/rune-compiler-syntax-tests.rbc: $(RUNE) tests/lib/compiler/syntax.sml FORCE
	$(RUNE) --library test/unit --library compiler tests/lib/compiler/syntax.sml -o $@
bin/rune-lsp-syntax-tests.rbc: $(RUNE) tests/lsp/syntax-tests.build tests/lsp/syntax-tests.sml $(wildcard lib/compiler/syntax/*.sml) FORCE
	$(RUNE) --build tests/lsp/syntax-tests.build -o $@
	touch $@
test-lsp-syntax: bin/rune-test
	$(RUNE_TEST) --tier test-lsp-syntax
bin/rune-lsp-documents-bench.rbc: $(RUNE) tools/lsp/documents-bench.sml src/main/lsp-documents-bench-main.sml tools/lsp/documents-bench.build FORCE
	$(RUNE) --build tools/lsp/documents-bench.build -o $@
	touch $@
test-lsp: test-lsp-protocol
bin/rune-lsp-documents-tests.rbc: $(RUNE) src/lsp/documents.sml src/lsp/sync.sml tests/lsp/edit-traces.sml tests/lsp/documents-tests.sml FORCE
	$(RUNE) --library test/unit --library lsp --library collections --library unicode --library json src/lsp/documents.sml src/lsp/sync.sml tests/lsp/edit-traces.sml tests/lsp/documents-tests.sml -o $@
test-lsp-documents: bin/rune-test
	$(RUNE_TEST) --tier test-lsp-documents
bin/rune-lsp-workspace-tests.rbc: $(RUNE) src/lsp/documents.sml src/lsp/sync.sml src/lsp/workspace.sml tests/lsp/workspace-tests.sml FORCE
	$(RUNE) --library test/unit --library lsp --library compiler --library collections --library unicode --library json src/lsp/documents.sml src/lsp/sync.sml src/lsp/workspace.sml tests/lsp/workspace-tests.sml -o $@
bin/rune-lsp-controller-tests.rbc: $(RUNE) src/lsp/documents.sml src/lsp/sync.sml src/lsp/workspace.sml src/lsp/worker-wire.sml src/lsp/controller.sml tests/lsp/controller-tests.sml FORCE
	$(RUNE) --library test/unit --library lsp --library compiler --library collections --library json --library jsonrpc --library unicode src/lsp/documents.sml src/lsp/sync.sml src/lsp/workspace.sml src/lsp/worker-wire.sml src/lsp/controller.sml tests/lsp/controller-tests.sml -o $@
# the measuring tools' times as JSON (tools/lsp/seconds.sml)
bin/rune-lsp-seconds-tests.rbc: $(RUNE) tools/lsp/seconds.sml tests/lsp/seconds-tests.sml FORCE
	$(RUNE) --library test/unit --library json tools/lsp/seconds.sml tests/lsp/seconds-tests.sml -o $@
.PHONY: test-lsp-seconds
test-lsp-seconds: bin/rune-test
	$(RUNE_TEST) --tier test-lsp-seconds
test-lsp-workspace: bin/rune-test
	$(RUNE_TEST) --tier test-lsp-workspace
# runelsp's own files, less its entry point
bin/rune-lsp-service-tests.rbc: $(RUNE) runelsp.build tests/lsp/service-tests.sml FORCE
	$(RUNE) --library test/unit --library compiler --library lsp --library collections --library binary --library digest --library json --library jsonrpc --library unicode \
	  $$($(RUNE) --plan runelsp.build | awk '$$1 == "program" { p = 1 } p && $$1 == "unit" && $$3 !~ /^src\/main\// { print $$3 }') \
	  tests/lsp/service-tests.sml -o $@
.PHONY: test-lsp-service
test-lsp-service: bin/rune-test
	$(RUNE_TEST) --tier test-lsp-service
# The programs of the language server's tests, each a test of the runner
# (tests/runner/main.sml, lsp/*), which makes what they need: this target and
# the test-lsp-* ones it ran are their aliases, for one release.
test-lsp-protocol: bin/rune-test
	$(RUNE_TEST) --tier test-lsp-protocol
# A kept analysis against a fresh one, edit by edit (tools/lsp/oracle.sml),
# every unit compared: the compiler's own build in the tag check (the level
# campaign), the third run
# cold from a store a compile of it made at -O0 (build/lsp/store,
# C.Analysis.store), which an analysis reads by the static configuration;
# HOL4's closure and MLton in the nightly tier, from the build files
# RUNE_ORACLE_HOL4 and RUNE_ORACLE_MLTON name (tests/lsp/README.md); MLton's
# recording run collects after each check, which keeps it within 15 GiB.
LSP_ORACLE_SRCS := tools/lsp/seconds.sml tools/lsp/oracle.sml src/main/lsp-oracle-main.sml
bin/rune-lsp-oracle.rbc: $(RUNE) $(LSP_ORACLE_SRCS) tools/lsp/oracle.build FORCE
	$(RUNE) --build tools/lsp/oracle.build -o $@
	touch $@
# What the server makes of a tree's files: contexts, prompts, implicit libraries
# and two builds over one library (tools/lsp/contexts.sml, tests/lsp/README.md)
bin/rune-lsp-contexts.rbc: $(RUNE) tools/lsp/seconds.sml tools/lsp/contexts.sml src/main/lsp-contexts-main.sml tools/lsp/contexts.build $(wildcard src/lsp/*.sml) FORCE
	$(RUNE) --build tools/lsp/contexts.build -o $@
	touch $@
bin/rune-lsp-replay.rbc: $(RUNE) tests/lsp/client.sml tools/lsp/seconds.sml tools/lsp/replay.sml tools/lsp/replay.build FORCE
	$(RUNE) --build tools/lsp/replay.build -o $@
	touch $@
ORACLE = bin/runevm --jit=opt --heap-limit
ORACLE_PATHS = placed,walked,rebound,loaded,cutoff,broken,failed,cancelled,query
# The oracle on the compiler's own build, in three runs that are three targets:
# as one job they took about 2,300 s of CPU and passed 3,600 s of wall under
# the load of make check as it was then (tests/lsp/README.md).
# test-lsp-oracle is all three. The tag check runs the walk in parts that
# run at once (lsp-oracle/walk/*, the oracle's --from and --until;
# tests/runner/main.sml), and the tag nightly the focus and store runs
# (campaign-only), whose answers are the walk's: the level campaign runs
# all three, make check (the level milestone) none.
.PHONY: test-lsp-oracle test-lsp-oracle-walk test-lsp-oracle-focus test-lsp-oracle-store test-lsp-oracle-corpora
test-lsp-oracle: test-lsp-oracle-walk test-lsp-oracle-focus test-lsp-oracle-store
test-lsp-oracle-walk: bin/rune-lsp-oracle.rbc bin/rune-lsp-contexts.rbc
	@mkdir -p build/lsp
	$(ORACLE) 4294967296 bin/rune-lsp-oracle.rbc --lib "$(abspath lib)" --build "$(abspath rune.build)" \
	  --scenarios tests/lsp/oracle/rune.tsv --out build/lsp/oracle-rune.jsonl --require placed,walked,rebound,cutoff,failed,cancelled,query
test-lsp-oracle-focus: bin/rune-lsp-oracle.rbc bin/rune-lsp-contexts.rbc
	@mkdir -p build/lsp
	$(ORACLE) 4294967296 bin/rune-lsp-oracle.rbc --lib "$(abspath lib)" --build "$(abspath rune.build)" \
	  --scenarios tests/lsp/oracle/rune.tsv --focus --out build/lsp/oracle-rune-focus.jsonl --share --require $(ORACLE_PATHS),opened,shared,byneed
test-lsp-oracle-store: bin/rune-lsp-oracle.rbc bin/rune-lsp-contexts.rbc
	@mkdir -p build/lsp
	rm -rf build/lsp/store
	$(RUNE) --units -O0 --build rune.build --cache-dir build/lsp/store -o build/lsp/store.rbc 2>/dev/null
	$(ORACLE) 4294967296 bin/rune-lsp-oracle.rbc --lib "$(abspath lib)" --build "$(abspath rune.build)" \
	  --scenarios tests/lsp/oracle/rune.tsv --focus --out build/lsp/oracle-rune-store.jsonl --store build/lsp/store \
	  --require $(ORACLE_PATHS),opened,stored,byneed
test-lsp-oracle-corpora: bin/rune-lsp-oracle.rbc
	@mkdir -p build/lsp
	$(ORACLE) 8589934592 bin/rune-lsp-oracle.rbc --lib "$(abspath lib)" --build "$(RUNE_ORACLE_HOL4)" \
	  --scenarios tests/lsp/oracle/hol4.tsv --focus --out build/lsp/oracle-hol4.jsonl --require placed,walked,rebound,loaded,cutoff,broken,failed,opened,byneed
	rm -rf build/lsp/store-hol4
	$(RUNE) --units --build "$(RUNE_ORACLE_HOL4)" --cache-dir build/lsp/store-hol4 -o build/lsp/store-hol4.rbc 2>/dev/null
	$(ORACLE) 8589934592 bin/rune-lsp-oracle.rbc --lib "$(abspath lib)" --build "$(RUNE_ORACLE_HOL4)" \
	  --scenarios tests/lsp/oracle/hol4.tsv --focus --store build/lsp/store-hol4 --out build/lsp/oracle-hol4-store.jsonl \
	  --require placed,walked,rebound,loaded,cutoff,broken,failed,opened,stored,byneed
	$(ORACLE) 16106127360 bin/rune-lsp-oracle.rbc --lib "$(abspath lib)" --build "$(RUNE_ORACLE_MLTON)" \
	  --scenarios tests/lsp/oracle/mlton.tsv --focus --collect --out build/lsp/oracle-mlton.jsonl \
	  --record build/lsp/oracle-mlton.record --require placed,walked,rebound,loaded,cutoff,broken,failed,opened,byneed
	$(ORACLE) 16106127360 bin/rune-lsp-oracle.rbc --lib "$(abspath lib)" --build "$(RUNE_ORACLE_MLTON)" \
	  --scenarios tests/lsp/oracle/mlton.tsv --focus --out build/lsp/oracle-mlton-against.jsonl --against build/lsp/oracle-mlton.record
# The scale target (D28; docs/language-server.md, The scale target): the
# generator of a tree of libraries and programs (tools/lsp/fixture.sml), the
# planning bench (tools/lsp/plan-bench.sml), and two tiers on them.
# test-lsp-scale, of the tag check (the level campaign, not make check),
# holds what the machine's load cannot move: at
# 100k files and 1000 builds, a plan of a library's file and of a program's
# reads no build outside the changed set, takes its memo where no build
# changed, and fits the worker's heap; on a generated build of
# 100k lines, cold from a store, a body edit elaborates its unit alone, an
# interface edit only the units whose usages it breaks, and at most 2 KB a
# line lives. test-lsp-scale-times, in the tag measure (no tier holds it)
# and on a machine of its own, as every timing is (docs/testing.md), holds
# the times: a plan at most 200 ms, a leaf comment's p95 at most 250 ms and
# hover's 50 ms through the server, and cold from a store within 2 s.
# test-lsp-scale-oracle, nightly, holds the
# kept analysis to a fresh one on every unit of the generated build after
# every edit: some 20 fresh analyses of 100k lines, half an hour, which
# test-lsp-oracle's walk (the tag check) does on the compiler's own build.
LSP_FIXTURE_DEPS := tools/lsp/fixture.sml src/main/lsp-fixture-main.sml tools/lsp/fixture.build
bin/rune-lsp-fixture.rbc: $(RUNE) $(LSP_FIXTURE_DEPS) FORCE
	$(RUNE) --build tools/lsp/fixture.build -o $@
	touch $@
bin/rune-lsp-plan-bench.rbc: $(RUNE) tools/lsp/seconds.sml tools/lsp/plan-bench.sml src/main/lsp-plan-bench-main.sml tools/lsp/plan-bench.build $(wildcard src/lsp/*.sml) FORCE
	$(RUNE) --build tools/lsp/plan-bench.build -o $@
	touch $@
SCALE = build/lsp/scale
# a library's file deep in its graph, and a program's own file, which the
# index of what each build names plans; both at the worker's 512 MiB heap
SCALE_PLAN = bin/runevm --jit=opt --heap-limit 536870912 bin/rune-lsp-plan-bench.rbc --lib "$(abspath lib)" --root $(SCALE)/plan --events --reads
SCALE_LIBRARY_FILE = libs/g026/l00799/m799_1.sml
SCALE_PROGRAM_FILE = apps/p00000.sml
# The fixtures take their generator after | and depend on what it is made
# from instead: its .rbc has the time of every make (above), and a fixture,
# the plan's of 10M lines, is made again only when its generator changes.
$(SCALE)/plan/fixture.json: $(RUNE) $(LSP_FIXTURE_DEPS) | bin/rune-lsp-fixture.rbc
	rm -rf $(SCALE)/plan
	bin/runevm --jit=opt bin/rune-lsp-fixture.rbc --out $(SCALE)/plan --lines 10000000 --files 100000 --builds 1000 --domains 32 --no-text
$(SCALE)/f100k/fixture.json: $(RUNE) $(LSP_FIXTURE_DEPS) | bin/rune-lsp-fixture.rbc
	rm -rf $(SCALE)/f100k
	bin/runevm --jit=opt bin/rune-lsp-fixture.rbc --out $(SCALE)/f100k --lines 100000 --files 1000 --builds 10
SCALE_STORE = rm -rf $(SCALE)/store && $(RUNE) --units -O0 --build $(SCALE)/f100k/apps/all.build --cache-dir $(SCALE)/store -o $(SCALE)/store.rbc 2>/dev/null
.PHONY: test-lsp-scale test-lsp-scale-times test-lsp-scale-oracle
test-lsp-scale: bin/rune-lsp-plan-bench.rbc bin/rune-lsp-oracle.rbc $(SCALE)/plan/fixture.json $(SCALE)/f100k/fixture.json
	$(SCALE_PLAN) --open $(SCALE_LIBRARY_FILE) --out $(SCALE)/plan.jsonl
	$(SCALE_PLAN) --open $(SCALE_PROGRAM_FILE) --out $(SCALE)/plan-program.jsonl
	$(SCALE_STORE)
	$(ORACLE) 4294967296 bin/rune-lsp-oracle.rbc --lib "$(abspath lib)" --build "$(abspath $(SCALE)/f100k/apps/all.build)" \
	  --scenarios tests/lsp/oracle/scale.tsv --focus --store $(SCALE)/store --no-fresh --collect --per-line 2048 --clients \
	  --out $(SCALE)/oracle.jsonl --require placed,walked,broken,stored,byneed
test-lsp-scale-oracle: bin/rune-lsp-oracle.rbc $(SCALE)/f100k/fixture.json
	$(SCALE_STORE)
	$(ORACLE) 4294967296 bin/rune-lsp-oracle.rbc --lib "$(abspath lib)" --build "$(abspath $(SCALE)/f100k/apps/all.build)" \
	  --scenarios tests/lsp/oracle/scale.tsv --focus --store $(SCALE)/store --clients \
	  --out $(SCALE)/oracle-fresh.jsonl --require placed,walked,broken,stored,byneed
test-lsp-scale-times: bin/runelsp bin/rune-lsp-replay.rbc bin/rune-lsp-plan-bench.rbc bin/rune-lsp-oracle.rbc $(SCALE)/plan/fixture.json $(SCALE)/f100k/fixture.json
	$(SCALE_PLAN) --open $(SCALE_LIBRARY_FILE) --out $(SCALE)/plan-times.jsonl --repeat 5 --limit 200
	$(SCALE_PLAN) --open $(SCALE_PROGRAM_FILE) --out $(SCALE)/plan-program-times.jsonl --repeat 5 --limit 200
	$(SCALE_STORE)
	$(ORACLE) 4294967296 bin/rune-lsp-oracle.rbc --lib "$(abspath lib)" --build "$(abspath $(SCALE)/f100k/apps/all.build)" \
	  --scenarios tests/lsp/oracle/scale.tsv --focus --store $(SCALE)/store --collect --no-fresh --cold-limit 2 \
	  --out $(SCALE)/oracle-times.jsonl
	RUNE_CACHE="$(abspath $(SCALE)/store)" bin/runevm bin/rune-lsp-replay.rbc "$(abspath bin/runevm)" "$(abspath bin/runelsp.rbc)" "$(abspath $(SCALE)/f100k)" "$(abspath lib)" \
	  "$(abspath $(SCALE)/f100k/apps/all.build)" "$(abspath $(SCALE)/f100k/apps/all.sml)" $(SCALE)/replay.json 1 34 \
	  --comments 20 --body 8 'val total = ref 0' 'val total = ref $$N' --limit comment 0.25 --limit hover 0.05 --limit edit-hover 0.05
.PHONY: test-lsp-replay
test-lsp-replay: bin/rune-test
	$(RUNE_TEST) --tier test-lsp-replay

# The frozen Basis and compiler libraries (docs/units.md, The cache): every unit of
# lib/basis compiled once, for each bytecode, into lib/cache, which every
# compile in units reads after its own cache and never writes; made again,
# empty first, when the compiler or the library changes. Compiled with the
# lint of every pass, which changes no byte of it, so that no unit a
# compile takes from there went unchecked (docs/plans/correctness/linting.md, M1);
# its entries are marked so, and a compile with the lint takes them (M9).
# And the index of every library (docs/build.md, A library's index), so that
# a compile or runedoc with no record of its own reads it, as it read the
# MANIFEST make wrote, rather than making it (the build-system roadmap's M12)
basis-cache: lib/cache/made lib/cache/indexes
BASIS_CACHE_REGISTERS = bin/rune --units --lint --basis all --library compiler --cache-dir lib/cache examples/hello.sml -o build/basis-cache.rbc
BASIS_CACHE_STACK = bin/rune --units --lint --basis all --library compiler --target=stack --cache-dir lib/cache examples/hello.sml -o build/basis-cache.stack.rbc
BASIS_CACHE_INDEXES = for d in $(patsubst %/library.build,%,$(filter %/library.build,$(LIBRARY_SOURCES))); do \
	  bin/rune --no-warnings --cache-dir lib/cache --basis-index $$d > /dev/null || exit 1; done
lib/cache/made: bin/rune bin/rune.rbc bin/runevm $(wildcard lib/basis/*.sml lib/basis/library.build lib/compiler/*.sml lib/compiler/*/*.sml lib/compiler/*.build)
	rm -rf lib/cache
	$(BASIS_CACHE_REGISTERS)
	$(BASIS_CACHE_STACK)
	touch $@
LIBRARY_SOURCES := $(shell find lib \( -path lib/cache -o -name '.*' -o -name MLB -o -name __pycache__ -o -name node_modules \) -prune -o \( -name '*.sml' -o -name '*.build' \) -print)
lib/cache/indexes: lib/cache/made $(LIBRARY_SOURCES)
	$(BASIS_CACHE_INDEXES)
	touch $@
# The frozen layer's stat memo taken again here, where lib/cache was made on
# another machine and unpacked (CI's jobs, which unpack the build's): the memo
# believes a source's hash only where its stat -- device, inode, the times it
# was written and changed -- is the one it kept (docs/units.md, The stat
# memo), which no copy keeps, so that every compile would read and hash the
# libraries' sources again, some 13 million instructions more for
# examples/hello.sml, which the budgets of tests/perf count. The compiles of
# lib/cache/made and lib/cache/indexes again on the layer as it is: each
# finds what it would make there and writes the memo; seconds, not the
# minute of a layer made anew.
.PHONY: basis-cache-stats
basis-cache-stats: lib/cache/made lib/cache/indexes
	$(BASIS_CACHE_REGISTERS)
	$(BASIS_CACHE_STACK)
	$(BASIS_CACHE_INDEXES)

# ---------------------------------------------------------------- environment
# `make doctor` reports on what Rune needs to build and test itself, with no
# host but the Rune release; SCOPE names scripts/doctor.sh's scopes instead
# (`make doctor SCOPE=all`: the hosts and what fetches them too). Targets
# depend (order-only) on a stamp per doctor scope, so each scope is checked
# once: again after `make clean` or when the script changes.
SCOPE ?=
doctor:
	@CC="$(CC)" sh scripts/doctor.sh $(foreach s,$(SCOPE),--scope $(s))
	@WINCC="$(WINCC)" WINCC32="$(WINCC32)" sh scripts/doctor.sh --scope windows || \
	  echo "doctor: the Windows tools are optional: only make windows and make test-windows need them"
	@PORTCC32="$(PORTCC32)" PPCCC="$(PPCCC)" PPCROOT="$(PPCROOT)" QEMUPPC="$(QEMUPPC)" \
	  sh scripts/doctor.sh --scope portability || \
	  echo "doctor: these are optional too: only make portability and make test-portability need them"
	@TSAN_CC="$(TSAN_CC)" sh scripts/doctor.sh --scope tsan || \
	  echo "doctor: optional too: only make vm-tsan and make test-tsan need it"

# ENVCHECK passes options to scripts/envcheck.sh: --slow, --commit-test,
# --json FILE, --markdown.
envcheck:
	@sh scripts/envcheck.sh $(ENVCHECK)

build/.doctor-%: scripts/doctor.sh
	@mkdir -p build
	@[ "$(DOCTOR)" = no ] || { CC="$(CC)" TSAN_CC="$(TSAN_CC)" WINCC="$(WINCC)" WINCC32="$(WINCC32)" sh scripts/doctor.sh --quiet --scope $* && touch $@; }

# ---------------------------------------------------------------- generated
gen: $(BUILDGEN)

$(BUILDFILES) &: $(PLANS) scripts/plan-files.sh scripts/gen-build-files.sh
	sh scripts/gen-build-files.sh "$(ROOT)"

# The plans the hosts read, printed again by the compiler there is, after an
# edit of a build file they were made from (docs/building.md, How a host gets
# its list). make check compares each with what the compiler prints.
.PHONY: plans
plans:
	@for p in $(PLANS) $(RUNE_ONLY_PLANS); do $(RUNE) --plan $${p%.plan}.build > $$p.$$$$ && mv -f $$p.$$$$ $$p || { rm -f $$p.$$$$; exit 1; }; done

# The version is git's (scripts/gen-version.sh): asked on every make, and
# written only when it changes, so that a new commit, a checkout or the first
# edit of a clean tree rebuilds what says it and nothing else does.
$(VERSIONGEN) &: FORCE
	@sh scripts/gen-version.sh "$(ROOT)"

.PHONY: FORCE
FORCE:

# The instruction sets are described in src/isa (docs/plans/middle-end.md,
# M1); runeisa writes from them the tables of the VM and the compiler and
# the .def files the scripts read, $(ISA_OUT). They are committed, so that
# the VM builds with a C compiler alone: `make isa` writes them again after
# a change to src/isa, and `make check-isa` (part of make check) fails when
# one of them is not what the descriptions give, with runeisa built by the
# self-hosted compiler (isa/rune; isa/mlton, MLton's build, is in the host
# suite mlton), or when a check of the descriptions does not refuse a
# description made wrong (runeisa --test, src/isa/isatest.sml). Both builds
# write the same files.
ISA_OUT := runtime/stack/opcodes.def runtime/prims.def $(GEN_C) $(GEN_SML)

isa: bin/runevm-stack bin/runeisa.rbc
	bin/runevm-stack bin/runeisa.rbc --root .

# (tests/runner/main.sml, isa/*; this target is their alias, for one release)
check-isa: bin/rune-test
	$(RUNE_TEST) --tier check-isa

bin/runeisa-mlton.bin: $(BUILDGEN) $(SOURCES_ISA) src/main/runeisa-mlton-main.sml | build/.doctor-mlton
	@mkdir -p bin
	$(MLTON) -output $@ build/runeisa.mlb

bin/runeisa-mlton: bin/runeisa-mlton.bin Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runeisa-mlton.bin" "$$@"\n' > $@
	chmod +x $@

bin/runeisa.rbc: bin/rune bin/rune.rbc build/config.sml $(SOURCES_ISA) src/main/runeisa-rune-main.sml
	$(RUNE_STACK) -o $@ build/config.sml $(SOURCES_ISA) src/main/runeisa-rune-main.sml

# The codecs of a unit's basis and of Mid are described in
# tools/codecs/compiler.sml (the build-system roadmap's D21; docs/units.md,
# Codecs): bin/rune-codecs writes from it the parts of
# lib/compiler/driver/unitbasis.sml, lib/compiler/core/midcodec.sml and
# lib/compiler/driver/unitmid.sml marked as generated -- each type's writer,
# reader, sameness and fingerprint -- which are committed, so that every host
# builds the compiler with no generator. `make codecs` writes them again after
# a change to the description, and `make check-codecs` (part of make check)
# fails when one of them is not what it gives, when a field added to a
# described type does not reach every traversal or a field left unmarked is
# not refused (rune-codecs --test), or when a toy whose type has a field its
# description has not compiles (rune-codecs --toy), as must the one whose
# description has it, whose writer, reader, sameness and fingerprint read it.
CODECS_SRCS := tools/codecs/codec.sml tools/codecs/emit.sml tools/codecs/compiler.sml tools/codecs/main.sml

bin/rune-codecs.rbc: $(CODECS_SRCS) $(RUNE)
	$(RUNE) $(CODECS_SRCS) -o $@

bin/rune-codecs: bin/rune-codecs.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" "$$d/rune-codecs.rbc" "$$@"\n' > $@
	chmod +x $@

codecs: bin/rune-codecs
	bin/rune-codecs --root .

check-codecs: bin/rune-codecs $(RUNE) bin/runevm
	bin/rune-codecs --root . --check
	bin/rune-codecs --test
	rm -rf build/codecs-toy
	bin/rune-codecs --toy build/codecs-toy
	$(RUNE) build/codecs-toy/toy.sml -o build/codecs-toy/toy.rbc
	$(RUNEVM_REGISTER) build/codecs-toy/toy.rbc
	@if $(RUNE) build/codecs-toy/stale.sml -o build/codecs-toy/stale.rbc 2> build/codecs-toy/stale.err; then \
	  echo "FAIL codecs: a type with a field its description has not compiled"; exit 1; \
	else grep -q 'records have different numbers of fields' build/codecs-toy/stale.err && echo "PASS toy: a field its description has not is a compile error"; fi

check-tools: bin/rune-codecs

# ---------------------------------------------------------------- compiler
# The compiler has no built-in library path, so each bin/rune* is a wrapper
# that passes --lib; the payload of a host build sits next to it as .bin.
# A --lib of the caller's comes later on the command line and so wins.
mlton: bin/rune-mlton

smlnj-legacy: bin/rune-smlnj-legacy

smlnj32: bin/rune-smlnj32

smlnj-dev: bin/rune-smlnj-dev

polyml: bin/rune-polyml

mlkit: bin/rune-mlkit

host-builds: mlton polyml

bin/rune-mlton.bin: $(BUILDGEN) $(SOURCES) $(GEN_SML) src/main/mlton-main.sml | build/.doctor-mlton
	@mkdir -p bin
	$(MLTON) -output $@ build/rune.mlb

bin/rune-mlton: bin/rune-mlton.bin Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\n$(RUNE_I)exec "$$d/rune-mlton.bin" --lib "$$d/../lib" "$$@"\n' > $@
	chmod +x $@

bin/rune-smlnj-legacy: $(BUILDGEN) $(SOURCES) $(GEN_SML) Makefile | build/.doctor-smlnj-legacy
	@mkdir -p bin
	$(MLBUILD) build/rune.cm Main.main bin/rune-smlnj-legacy.heap
	printf '#!/bin/sh\nd=$$(dirname "$$0")\n$(RUNE_I)exec "%s" @SMLload="$$d/rune-smlnj-legacy.heap" --lib "$$d/../lib" "$$@"\n' "$(SMLNJ)" > $@
	chmod +x $@

# The 32-bit SML/NJ (31-bit int and word) catches code that depends on the
# width of int. SML/NJ 110.99.9's two builds take turns, since CM keeps the
# 64-bit's and the 32-bit's in the same .cm directories: rune-smlnj32 after
# rune-smlnj-legacy where its SML/NJ is installed, so that where one width alone is
# (make hosts HOSTS=smlnj32, the nightly's job of that host) its builds do
# not wait for the other's, which could not be made.
SMLNJ_LEGACY_HERE := $(wildcard $(MLBUILD))
SMLNJ32_HERE := $(wildcard $(MLBUILD32))
bin/rune-smlnj32: $(BUILDGEN) $(SOURCES) $(GEN_SML) Makefile | build/.doctor-smlnj32 $(if $(SMLNJ_LEGACY_HERE),bin/rune-smlnj-legacy)
	@mkdir -p bin
	$(MLBUILD32) build/rune.cm Main.main bin/rune-smlnj32.heap
	printf '#!/bin/sh\nd=$$(dirname "$$0")\n$(RUNE_I)exec "%s" @SMLload="$$d/rune-smlnj32.heap" --lib "$$d/../lib" "$$@"\n' "$(SMLNJ32)" > $@
	chmod +x $@

# 2026.2 writes CM metadata in .cm, as 110.99.9 does, and that name is fixed
# in its heap. The group it compiles is a copy under build/smlnj-dev-root
# whose sources are symlinks, so the binfiles are not the legacy compilers'.
bin/rune-smlnj-dev: $(BUILDGEN) $(SOURCES) $(GEN_SML) Makefile | build/.doctor-smlnj-dev
	@mkdir -p bin
	cm=$$(sh scripts/smlnj-dev-root.sh build/rune.cm); \
	  $(MLBUILD_DEV) "$$cm" Main.main bin/rune-smlnj-dev.heap
	printf '#!/bin/sh\nd=$$(dirname "$$0")\n$(RUNE_I)exec "%s" @SMLload="$$d/rune-smlnj-dev.heap" --lib "$$d/../lib" "$$@"\n' "$(SMLNJ_DEV)" > $@
	chmod +x $@

# Poly/ML's programs start with a heap of POLYML_HEAP megabytes (-H): at
# Poly/ML's own initial size its collector takes most of the compiler's time,
# the more so the larger the program (the compiler compiling itself: 22G
# instructions with one collector thread, 3.6G with -H 1024, as many as
# MLton's build; docs/plans/performance.md, M1). The heap still grows
# beyond it, and only what is used is resident.
POLYML_HEAP ?= 1024

bin/rune-polyml.bin: $(BUILDGEN) $(SOURCES) $(GEN_SML) src/main/polyml-main.sml | build/.doctor-polyml
	@mkdir -p bin
	$(POLYC) -o $@ build/polyml-build.sml

bin/rune-polyml: bin/rune-polyml.bin Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\n$(RUNE_I)exec "$$d/rune-polyml.bin" -H $(POLYML_HEAP) --lib "$$d/../lib" "$$@"\n' > $@
	chmod +x $@

# MLKit finds its library through SML_LIB and keeps its object files in MLB/
# beside every source and in the directory it runs from, so its builds of the
# compiler and of the other programs come one after another, as SML/NJ's do.
MLKIT_BUILD = SML_LIB=$(MLKIT_LIB) $(MLKIT) -j $(JOBS)

bin/rune-mlkit.bin: $(BUILDGEN) $(SOURCES) $(GEN_SML) src/main/mlkit-main.sml scripts/mlkit-build-root.sh | build/.doctor-mlkit
	@mkdir -p bin
	mlb=$$(sh scripts/mlkit-build-root.sh build/rune-mlkit.mlb); $(MLKIT_BUILD) -o $@ "$$mlb"

bin/rune-mlkit: bin/rune-mlkit.bin Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\n$(RUNE_I)exec "$$d/rune-mlkit.bin" --lib "$$d/../lib" "$$@"\n' > $@
	chmod +x $@

# ---------------------------------------------------------------- rhc
# rhc, the Haskell 98 compiler of the haskell98 roadmap
# (docs/plans/language/haskell98.md), which Rune alone builds (D42). Its
# Config is its own, over rhc.plan (scripts/gen-version.sh --config;
# docs/building.md, The compiler's identity): written on every make, as
# build/config.sml is, and only when it changes.
.PHONY: rhc test-rhc
rhc: bin/rhc
# rhc's tests (tests/hs/core; tests/runner/hscore.sml): most in make check
# (the level milestone), all in the level campaign, hs/core/vm-rest and
# hs/units/random of them in the tag nightly
test-rhc: bin/rhc vm bin/rune-test
	$(RUNE_TEST) --tier test-rhc
src/rhc/config.sml: FORCE | $(VERSIONGEN)
	@sh scripts/gen-version.sh --config rhc.plan $@
bin/rhc.rbc: $(RUNE) rhc.build $(SOURCES_RHC) src/main/rune-hooks.sml src/main/rhc-main.sml
	@mkdir -p bin
	$(RUNE) --build rhc.build -o $@
	touch $@
# rhc's snapshot (D45's A, rulings 66 and 67; docs/units.md, rhc's units):
# the library of share/rhc compiled once into a store, which bin/rhc names
# as a layer, read only (--snapshot), so that a check or a compile takes
# the library's units from it and reads, checks and desugars a program's
# own modules alone. Made from a Main that imports every module of the
# library, in each order of a match, which a unit's configuration holds
# (D34: the Report's at -O0 and -O1, Sestoft's trees at -O2 and above, so
# that a compile at any level finds the library's units), at RUNE_LINT=2,
# so that its entries, HsLint's part of each unit
# among them, stand for a compile at any level; a unit's entry holds no
# code, so one snapshot serves every target. The directory it names is the
# one bin/rhc gives, $(CURDIR)/bin/../share/rhc. The store is kept between
# makes, an entry keyed by rhc's configuration and the library's texts,
# and after each make holds the configurations of the rhc that made it
# alone (--prune-store drops the others, file by file as the store's trim
# drops what it drops).
# One snapshot holds every language's library (the haskell2010 roadmap's
# D1 and M6): a Main for each, of its language, imports the modules its
# library's descriptor lists (src/rhc/library.sml, `rhc --language=L
# --library-modules`; that roadmap's M4), and the library is in a unit's
# configuration, so that each language's units are configurations of
# their own, both kept, and bin/rhc names the one snapshot whatever
# --language says. Each line of rhc here names its language, or is of
# none (--prune-store), so that neither RHC_LANGUAGE nor rhc's default
# reaches the snapshot (the haskell2010 roadmap's D3 and M28).
RHC_SHARE := $(shell find share/rhc \( -name '.*' -o -name MLB -o -name __pycache__ -o -name node_modules \) -prune -o -type f -print 2>/dev/null)
RHC_LANGUAGES := haskell98 haskell2010
bin/rhc.layer: bin/rhc.rbc bin/runevm $(RHC_SHARE)
	for l in $(RHC_LANGUAGES); do \
	  mkdir -p build/rhc-layer/$$l && \
	  ms=$$(bin/runevm bin/rhc.rbc --language=$$l --library-modules) && \
	  { for m in $$ms; do echo "import $$m"; done; printf 'main :: IO ()\nmain = return ()\n'; } > build/rhc-layer/$$l/Main.hs || exit 1; \
	  for o in report sestoft; do \
	    RUNE_LINT=2 bin/runevm bin/rhc.rbc --share "$(CURDIR)/bin/../share/rhc" --language=$$l --store $@ --match=$$o \
	      build/rhc-layer/$$l/Main.hs -o build/rhc-layer/$$l/main.rbc < /dev/null || exit 1; \
	  done; \
	done
	bin/runevm bin/rhc.rbc --prune-store $@
	touch $@
bin/rhc: bin/rhc.rbc bin/rhc.layer bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(cd "$$(dirname "$$0")" && pwd -P)\nif [ -d "$$d/rhc.layer" ]; then exec "$$d/runevm" "$$d/rhc.rbc" --share "$$d/../share/rhc" --runtime "$$d/../build" --snapshot "$$d/rhc.layer" "$$@"; fi\nexec "$$d/runevm" "$$d/rhc.rbc" --share "$$d/../share/rhc" --runtime "$$d/../build" "$$@"\n' > $@
	chmod +x $@
check-tools: bin/rhc

# ---------------------------------------------------------------- rprolog
# rprolog, the ISO Prolog + SWI-Prolog extensions compiler of the prolog roadmap
# (docs/plans/language/prolog.md), which Rune alone builds (D17).
.PHONY: rprolog test-rprolog
rprolog: bin/rprolog
test-rprolog: bin/rprolog vm bin/rune-test
	$(RUNE_TEST) --tier test-rprolog
src/rprolog/config.sml: FORCE | $(VERSIONGEN)
	@sh scripts/gen-version.sh --config rprolog.plan $@
bin/rprolog.rbc: $(RUNE) rprolog.build $(SOURCES_RPROLOG) src/main/rune-hooks.sml src/main/rprolog-main.sml
	@mkdir -p bin
	$(RUNE) --build rprolog.build -o $@
	touch $@
# The support layers compile with --cache-dir lib/cache, after lib/cache/made, whose
# rule empties lib/cache first (rm -rf): at once, the rm fails on what they write.
RPROLOG_SUPPORT_SRCS := $(wildcard lib/collections/*.sml lib/binary/*.sml lib/unicode/*.sml lib/source/*.sml lib/rational/*.sml lib/bdd/*.sml lib/simplex/*.sml lib/fd/*.sml lib/language/prolog/syntax/*.sml lib/language/prolog/wam/*.sml lib/language/prolog/runtime/*.sml)
bin/rprolog.support.layer/.done: $(RUNE) $(RPROLOG_SUPPORT_SRCS) lib/language/prolog/library.build | lib/cache/made
	@mkdir -p bin/rprolog.support.layer/registers bin/rprolog.support.layer/stack build/rprolog-support
	$(RUNE) --units --cache-dir lib/cache --emit-units bin/rprolog.support.layer/registers --library language/prolog lib/language/prolog/runtime/support_entry.sml -o build/rprolog-support/support.reg.rbc
	$(RUNE) --units --target=stack --cache-dir lib/cache --emit-units bin/rprolog.support.layer/stack --library language/prolog lib/language/prolog/runtime/support_entry.sml -o build/rprolog-support/support.stack.rbc
	touch $@
RPROLOG_SHARE := $(shell find share/rprolog \( -name '.*' -o -name __pycache__ \) -prune -o -type f -print 2>/dev/null)
bin/rprolog.stdlib.layer/.done: bin/rprolog.rbc bin/rprolog.support.layer/.done bin/runevm $(RPROLOG_SHARE)
	@rm -rf bin/rprolog.stdlib.layer
	bin/runevm bin/rprolog.rbc --share "$(CURDIR)/share/rprolog" --support "$(CURDIR)/bin/rprolog.support.layer" --emit-stdlib bin/rprolog.stdlib.layer
	touch $@
bin/rprolog.layer: bin/rprolog.rbc bin/rprolog.support.layer/.done bin/rprolog.stdlib.layer/.done bin/runevm $(RPROLOG_SHARE)
	@mkdir -p build/rprolog-layer
	printf ':- initialization(true).\n' > build/rprolog-layer/iso_warm.pl
	printf ':- use_module(library(lists)).\n:- use_module(library(coroutining)).\n:- use_module(library(chr)).\n:- use_module(library(clpb)).\n:- use_module(library(clpfd)).\n:- use_module(library(tabling)).\n:- initialization(true).\n' > build/rprolog-layer/swi_warm.pl
	RUNE_LINT=2 bin/runevm --heap-limit 536870912 bin/rprolog.rbc --share "$(CURDIR)/bin/../share/rprolog" --support "$(CURDIR)/bin/rprolog.support.layer" --stdlib "$(CURDIR)/bin/rprolog.stdlib.layer" --store $@ --strict-iso --check-only build/rprolog-layer/iso_warm.pl < /dev/null
	RUNE_LINT=2 bin/runevm --heap-limit 536870912 bin/rprolog.rbc --share "$(CURDIR)/bin/../share/rprolog" --support "$(CURDIR)/bin/rprolog.support.layer" --stdlib "$(CURDIR)/bin/rprolog.stdlib.layer" --store $@ --extensions=swi --check-only build/rprolog-layer/swi_warm.pl < /dev/null
	bin/runevm --heap-limit 536870912 bin/rprolog.rbc --prune-store $@
	touch $@
bin/rprolog: bin/rprolog.rbc bin/rprolog.support.layer/.done bin/rprolog.stdlib.layer/.done bin/rprolog.layer bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(cd "$$(dirname "$$0")" && pwd -P)\nset -- --share "$$d/../share/rprolog" --runtime "$$d/../build" --support "$$d/rprolog.support.layer" "$$@"\nif [ -d "$$d/rprolog.stdlib.layer" ]; then set -- --stdlib "$$d/rprolog.stdlib.layer" "$$@"; fi\nif [ -d "$$d/rprolog.layer" ]; then set -- --snapshot "$$d/rprolog.layer" "$$@"; fi\nexec "$$d/runevm" "$$d/rprolog.rbc" "$$@"\n' > $@
	chmod +x $@
check-tools: bin/rprolog

# ---------------------------------------------------------------- rscheme
# rscheme, the multi-standard Scheme compiler and interpreter
# (docs/plans/language/scheme.md), which Rune alone builds (D17).
.PHONY: rscheme test-rscheme
rscheme: bin/rscheme
test-rscheme: bin/rscheme vm bin/rune-test
	$(RUNE_TEST) --tier test-rscheme
src/rscheme/config.sml: FORCE | $(VERSIONGEN)
	@sh scripts/gen-version.sh --config rscheme.plan $@
bin/rscheme.rbc: $(RUNE) rscheme.build $(SOURCES_RSCHEME) src/main/rune-hooks.sml src/main/rscheme-main.sml
	@mkdir -p bin
	$(RUNE) --build rscheme.build -o $@
	touch $@
RSCHEME_SUPPORT_SRCS := $(filter-out lib/language/scheme/runtime/scm_eval_bridge.sml lib/language/scheme/runtime/eval_entry.sml,$(wildcard lib/collections/*.sml lib/binary/*.sml lib/unicode/*.sml lib/rational/*.sml lib/random/*.sml lib/pretty/*.sml lib/io/*.sml lib/tensor/*.sml lib/math/float/*.sml lib/language/scheme/runtime/*.sml))
bin/rscheme.support.layer/.done: $(RUNE) $(RSCHEME_SUPPORT_SRCS) lib/language/scheme/runtime/runtime.build lib/language/scheme/runtime/support_layer.build | lib/cache/made
	@mkdir -p bin/rscheme.support.layer/registers bin/rscheme.support.layer/stack build/rscheme-support
	$(RUNE) --units --cache-dir lib/cache --emit-units bin/rscheme.support.layer/registers --build lib/language/scheme/runtime/support_layer.build -o build/rscheme-support/support.reg.rbc
	$(RUNE) --units --target=stack --cache-dir lib/cache --emit-units bin/rscheme.support.layer/stack --build lib/language/scheme/runtime/support_layer.build -o build/rscheme-support/support.stack.rbc
	touch $@
RSCHEME_EVAL_SRCS := $(RSCHEME_SUPPORT_SRCS) $(wildcard lib/sexpr/*.sml lib/language/scheme/syntax/*.sml lib/language/scheme/core/*.sml lib/language/scheme/expand/*.sml) lib/language/scheme/runtime/scm_eval_bridge.sml lib/language/scheme/runtime/eval_entry.sml
bin/rscheme.eval.layer/.done: $(RUNE) bin/rune-build bin/rscheme.support.layer/.done $(RSCHEME_EVAL_SRCS) lib/language/scheme/runtime/runtime.build lib/language/scheme/syntax/syntax.build lib/language/scheme/core/core.build lib/language/scheme/expand/expand.build lib/language/scheme/runtime/eval_runtime.build | lib/cache/made
	@rm -rf build/rscheme-eval/stage bin/rscheme.eval.layer
	@mkdir -p build/rscheme-eval/stage/registers build/rscheme-eval/stage/stack bin/rscheme.eval.layer/registers bin/rscheme.eval.layer/stack
	$(RUNE) --units --cache-dir lib/cache --emit-units build/rscheme-eval/stage/registers --build lib/language/scheme/runtime/eval_runtime.build -o build/rscheme-eval/eval.reg.rbc
	$(RUNE) --units --target=stack --cache-dir lib/cache --emit-units build/rscheme-eval/stage/stack --build lib/language/scheme/runtime/eval_runtime.build -o build/rscheme-eval/eval.stack.rbc
	@for tgt in registers stack; do \
	  bin/rune-build eval-delta \
	    "bin/rscheme.support.layer/$$tgt" "build/rscheme-eval/stage/$$tgt" "bin/rscheme.eval.layer/$$tgt"; \
	done
	touch $@
RSCHEME_SHARE := $(shell find share/rscheme \( -name '.*' -o -name __pycache__ \) -prune -o -type f -print 2>/dev/null)
bin/rscheme.stdlib.layer/.done: bin/rscheme.rbc bin/rscheme.support.layer/.done bin/rscheme.eval.layer/.done bin/runevm $(RSCHEME_SHARE)
	@rm -rf bin/rscheme.stdlib.layer
	bin/runevm bin/rscheme.rbc --share "$(CURDIR)/share/rscheme" --support "$(CURDIR)/bin/rscheme.support.layer" --eval-support "$(CURDIR)/bin/rscheme.eval.layer" --emit-stdlib bin/rscheme.stdlib.layer
	touch $@
bin/rscheme.layer/.done: bin/rscheme.rbc bin/rscheme.support.layer/.done bin/rscheme.eval.layer/.done bin/rscheme.stdlib.layer/.done bin/runevm $(RSCHEME_SHARE)
	@mkdir -p bin/rscheme.layer build/rscheme-layer
	printf '(import (scheme base) (scheme case-lambda) (scheme char) (scheme complex) (scheme cxr) (scheme eval) (scheme file) (scheme inexact) (scheme lazy) (scheme load) (scheme process-context) (scheme r5rs) (scheme read) (scheme repl) (scheme time) (scheme write))\n0\n' > build/rscheme-layer/r7rs_warm.scm
	printf '#!r6rs\n(import (rnrs (6)) (rnrs eval (6)) (rnrs mutable-pairs (6)) (rnrs mutable-strings (6)) (rnrs r5rs (6)) (rnrs syntax-case (6)))\n0\n' > build/rscheme-layer/r6rs_warm.scm
	printf '(import (scheme base) (srfi 1) (srfi 2) (srfi 6) (srfi 8) (srfi 9) (srfi 11) (prefix (srfi 13) s13:) (prefix (srfi 14) s14:) (srfi 16) (srfi 26) (srfi 27) (prefix (srfi 28) s28:) (srfi 39) (prefix (srfi 48) s48:) (srfi 69) (srfi 95) (srfi 111) (srfi 151))\n0\n' > build/rscheme-layer/srfi_r7rs_warm.scm
	printf '#!r6rs\n(import (rnrs base (6)) (prefix (srfi 1) s1:) (srfi 2) (srfi 6) (srfi 8) (srfi 9) (srfi 11) (prefix (srfi 13) s13:) (prefix (srfi 14) s14:) (srfi 16) (srfi 26) (srfi 27) (prefix (srfi 28) s28:) (srfi 39) (prefix (srfi 48) s48:) (srfi 69) (srfi 95) (srfi 111) (srfi 151))\n0\n' > build/rscheme-layer/srfi_r6rs_warm.scm
	RUNE_LINT=2 bin/runevm --heap-limit 536870912 bin/rscheme.rbc --share "$(CURDIR)/share/rscheme" --support "$(CURDIR)/bin/rscheme.support.layer" --eval-support "$(CURDIR)/bin/rscheme.eval.layer" --stdlib "$(CURDIR)/bin/rscheme.stdlib.layer" --store bin/rscheme.layer --language=r7rs-small --check-only build/rscheme-layer/r7rs_warm.scm
	RUNE_LINT=2 bin/runevm --heap-limit 536870912 bin/rscheme.rbc --share "$(CURDIR)/share/rscheme" --support "$(CURDIR)/bin/rscheme.support.layer" --eval-support "$(CURDIR)/bin/rscheme.eval.layer" --stdlib "$(CURDIR)/bin/rscheme.stdlib.layer" --store bin/rscheme.layer --language=r6rs --phasing=explicit --check-only build/rscheme-layer/r6rs_warm.scm
	RUNE_LINT=2 bin/runevm --heap-limit 536870912 bin/rscheme.rbc --share "$(CURDIR)/share/rscheme" --support "$(CURDIR)/bin/rscheme.support.layer" --eval-support "$(CURDIR)/bin/rscheme.eval.layer" --stdlib "$(CURDIR)/bin/rscheme.stdlib.layer" --store bin/rscheme.layer --language=r6rs --phasing=implicit --check-only build/rscheme-layer/r6rs_warm.scm
	RUNE_LINT=2 bin/runevm --heap-limit 536870912 bin/rscheme.rbc --share "$(CURDIR)/share/rscheme" --support "$(CURDIR)/bin/rscheme.support.layer" --eval-support "$(CURDIR)/bin/rscheme.eval.layer" --stdlib "$(CURDIR)/bin/rscheme.stdlib.layer" --store bin/rscheme.layer --language=r7rs-small --ext=srfi --check-only build/rscheme-layer/srfi_r7rs_warm.scm
	RUNE_LINT=2 bin/runevm --heap-limit 536870912 bin/rscheme.rbc --share "$(CURDIR)/share/rscheme" --support "$(CURDIR)/bin/rscheme.support.layer" --eval-support "$(CURDIR)/bin/rscheme.eval.layer" --stdlib "$(CURDIR)/bin/rscheme.stdlib.layer" --store bin/rscheme.layer --language=r6rs --phasing=explicit --ext=srfi --check-only build/rscheme-layer/srfi_r6rs_warm.scm
	RUNE_LINT=2 bin/runevm --heap-limit 536870912 bin/rscheme.rbc --share "$(CURDIR)/share/rscheme" --support "$(CURDIR)/bin/rscheme.support.layer" --eval-support "$(CURDIR)/bin/rscheme.eval.layer" --stdlib "$(CURDIR)/bin/rscheme.stdlib.layer" --store bin/rscheme.layer --language=r6rs --phasing=implicit --ext=srfi --check-only build/rscheme-layer/srfi_r6rs_warm.scm
	bin/runevm --heap-limit 536870912 bin/rscheme.rbc --prune-store bin/rscheme.layer
	touch $@
bin/rscheme: bin/rscheme.rbc bin/rscheme.support.layer/.done bin/rscheme.eval.layer/.done bin/rscheme.stdlib.layer/.done bin/rscheme.layer/.done bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(cd "$$(dirname "$$0")" && pwd -P)\nset -- --share "$$d/../share/rscheme" --runtime "$$d/../build" --support "$$d/rscheme.support.layer" --eval-support "$$d/rscheme.eval.layer" "$$@"\nif [ -d "$$d/rscheme.stdlib.layer" ]; then set -- --stdlib "$$d/rscheme.stdlib.layer" "$$@"; fi\nif [ -d "$$d/rscheme.layer" ]; then set -- --snapshot "$$d/rscheme.layer" "$$@"; fi\nexec "$$d/runevm" "$$d/rscheme.rbc" "$$@"\n' > $@
	chmod +x $@
check-tools: bin/rscheme

# ---------------------------------------------------------------- rlisp
# rlisp, the ANSI Common Lisp compiler and interpreter
# (docs/plans/language/lisp.md), which Rune alone builds (D17).
.PHONY: rlisp test-rlisp
rlisp: bin/rlisp
test-rlisp: bin/rlisp vm bin/rune-test
	$(RUNE_TEST) --tier test-rlisp
src/rlisp/config.sml: FORCE | $(VERSIONGEN)
	@sh scripts/gen-version.sh --config rlisp.plan $@
bin/rlisp.rbc: $(RUNE) rlisp.build $(SOURCES_RLISP) src/main/rune-hooks.sml src/main/rlisp-main.sml
	@mkdir -p bin
	$(RUNE) --build rlisp.build -o $@
	touch $@
RLISP_SUPPORT_SRCS := $(filter-out lib/language/lisp/runtime/cl_eval_bridge_sig.sml lib/language/lisp/runtime/cl_eval_bridge.sml lib/language/lisp/runtime/eval_entry.sml,$(wildcard lib/collections/*.sml lib/binary/*.sml lib/unicode/*.sml lib/rational/*.sml lib/pretty/*.sml lib/io/*.sml lib/tensor/*.sml lib/math/float/*.sml lib/bdd/*.sml lib/random/*.sml lib/language/lisp/pkg/*.sml lib/language/lisp/runtime/*.sml))
bin/rlisp.support.layer/.done: $(RUNE) $(RLISP_SUPPORT_SRCS) lib/language/lisp/runtime/runtime.build lib/language/lisp/runtime/support_layer.build | lib/cache/made
	@mkdir -p bin/rlisp.support.layer/registers bin/rlisp.support.layer/stack build/rlisp-support
	$(RUNE) --units --cache-dir lib/cache --emit-units bin/rlisp.support.layer/registers --build lib/language/lisp/runtime/support_layer.build -o build/rlisp-support/support.reg.rbc
	$(RUNE) --units --target=stack --cache-dir lib/cache --emit-units bin/rlisp.support.layer/stack --build lib/language/lisp/runtime/support_layer.build -o build/rlisp-support/support.stack.rbc
	touch $@
RLISP_EVAL_SRCS := $(RLISP_SUPPORT_SRCS) $(wildcard lib/io/*.sml lib/sexpr/*.sml lib/language/lisp/syntax/*.sml lib/language/lisp/core/*.sml lib/language/lisp/expand/*.sml) lib/language/lisp/runtime/cl_eval_bridge_sig.sml lib/language/lisp/runtime/cl_eval_bridge.sml lib/language/lisp/runtime/eval_entry.sml
bin/rlisp.eval.layer/.done: $(RUNE) bin/rune-build bin/rlisp.support.layer/.done $(RLISP_EVAL_SRCS) lib/language/lisp/runtime/runtime.build lib/language/lisp/pkg/pkg.build lib/language/lisp/syntax/syntax.build lib/language/lisp/core/core.build lib/language/lisp/expand/expand.build lib/language/lisp/runtime/eval_runtime.build | lib/cache/made
	@rm -rf build/rlisp-eval/stage bin/rlisp.eval.layer
	@mkdir -p build/rlisp-eval/stage/registers build/rlisp-eval/stage/stack bin/rlisp.eval.layer/registers bin/rlisp.eval.layer/stack
	$(RUNE) --units --cache-dir lib/cache --emit-units build/rlisp-eval/stage/registers --build lib/language/lisp/runtime/eval_runtime.build -o build/rlisp-eval/eval.reg.rbc
	$(RUNE) --units --target=stack --cache-dir lib/cache --emit-units build/rlisp-eval/stage/stack --build lib/language/lisp/runtime/eval_runtime.build -o build/rlisp-eval/eval.stack.rbc
	@for tgt in registers stack; do \
	  bin/rune-build eval-delta \
	    "bin/rlisp.support.layer/$$tgt" "build/rlisp-eval/stage/$$tgt" "bin/rlisp.eval.layer/$$tgt"; \
	done
	touch $@
RLISP_SHARE := $(shell find share/rlisp \( -name '.*' -o -name __pycache__ \) -prune -o -type f -print 2>/dev/null)
bin/rlisp.stdlib.layer/.done: bin/rlisp.rbc bin/rlisp.support.layer/.done bin/rlisp.eval.layer/.done bin/runevm $(RLISP_SHARE)
	@rm -rf bin/rlisp.stdlib.layer
	bin/runevm bin/rlisp.rbc --share "$(CURDIR)/share/rlisp" --support "$(CURDIR)/bin/rlisp.support.layer" --eval-support "$(CURDIR)/bin/rlisp.eval.layer" --emit-stdlib bin/rlisp.stdlib.layer
	touch $@
bin/rlisp.layer/.done: bin/rlisp.rbc bin/rlisp.support.layer/.done bin/rlisp.eval.layer/.done bin/rlisp.stdlib.layer/.done bin/runevm $(RLISP_SHARE)
	@rm -rf bin/rlisp.layer build/rlisp-layer
	@mkdir -p bin/rlisp.layer build/rlisp-layer
	printf '0\n' > build/rlisp-layer/warm.lisp
	bin/runevm --heap-limit 536870912 bin/rlisp.rbc --share "$(CURDIR)/share/rlisp" --support "$(CURDIR)/bin/rlisp.support.layer" --eval-support "$(CURDIR)/bin/rlisp.eval.layer" --stdlib "$(CURDIR)/bin/rlisp.stdlib.layer" --store bin/rlisp.layer --language=ansi -o build/rlisp-layer/warm_ansi.rbc build/rlisp-layer/warm.lisp
	bin/runevm --heap-limit 536870912 bin/rlisp.rbc --share "$(CURDIR)/share/rlisp" --support "$(CURDIR)/bin/rlisp.support.layer" --eval-support "$(CURDIR)/bin/rlisp.eval.layer" --stdlib "$(CURDIR)/bin/rlisp.stdlib.layer" --store bin/rlisp.layer --target=stack --language=ansi -o build/rlisp-layer/warm_ansi_stack.rbc build/rlisp-layer/warm.lisp
	bin/runevm --heap-limit 536870912 bin/rlisp.rbc --share "$(CURDIR)/share/rlisp" --support "$(CURDIR)/bin/rlisp.support.layer" --eval-support "$(CURDIR)/bin/rlisp.eval.layer" --stdlib "$(CURDIR)/bin/rlisp.stdlib.layer" --store bin/rlisp.layer --ext=mop -o build/rlisp-layer/warm_mop.rbc build/rlisp-layer/warm.lisp
	bin/runevm --heap-limit 536870912 bin/rlisp.rbc --share "$(CURDIR)/share/rlisp" --support "$(CURDIR)/bin/rlisp.support.layer" --eval-support "$(CURDIR)/bin/rlisp.eval.layer" --stdlib "$(CURDIR)/bin/rlisp.stdlib.layer" --store bin/rlisp.layer --ext=gray-streams -o build/rlisp-layer/warm_gray.rbc build/rlisp-layer/warm.lisp
	bin/runevm --heap-limit 536870912 bin/rlisp.rbc --share "$(CURDIR)/share/rlisp" --support "$(CURDIR)/bin/rlisp.support.layer" --eval-support "$(CURDIR)/bin/rlisp.eval.layer" --stdlib "$(CURDIR)/bin/rlisp.stdlib.layer" --store bin/rlisp.layer --ext=pln -o build/rlisp-layer/warm_pln.rbc build/rlisp-layer/warm.lisp
	bin/runevm --heap-limit 536870912 bin/rlisp.rbc --share "$(CURDIR)/share/rlisp" --support "$(CURDIR)/bin/rlisp.support.layer" --eval-support "$(CURDIR)/bin/rlisp.eval.layer" --stdlib "$(CURDIR)/bin/rlisp.stdlib.layer" --store bin/rlisp.layer --ext=extensible-sequences -o build/rlisp-layer/warm_seq.rbc build/rlisp-layer/warm.lisp
	bin/runevm --heap-limit 536870912 bin/rlisp.rbc --share "$(CURDIR)/share/rlisp" --support "$(CURDIR)/bin/rlisp.support.layer" --eval-support "$(CURDIR)/bin/rlisp.eval.layer" --stdlib "$(CURDIR)/bin/rlisp.stdlib.layer" --store bin/rlisp.layer --ext=os -o build/rlisp-layer/warm_os.rbc build/rlisp-layer/warm.lisp
	bin/runevm --heap-limit 536870912 bin/rlisp.rbc --share "$(CURDIR)/share/rlisp" --support "$(CURDIR)/bin/rlisp.support.layer" --eval-support "$(CURDIR)/bin/rlisp.eval.layer" --stdlib "$(CURDIR)/bin/rlisp.stdlib.layer" --store bin/rlisp.layer --extensions=modern -o build/rlisp-layer/warm_modern.rbc build/rlisp-layer/warm.lisp
	bin/runevm --heap-limit 536870912 bin/rlisp.rbc --share "$(CURDIR)/share/rlisp" --support "$(CURDIR)/bin/rlisp.support.layer" --eval-support "$(CURDIR)/bin/rlisp.eval.layer" --stdlib "$(CURDIR)/bin/rlisp.stdlib.layer" --store bin/rlisp.layer --target=stack --extensions=modern -o build/rlisp-layer/warm_modern_stack.rbc build/rlisp-layer/warm.lisp
	bin/runevm --heap-limit 536870912 bin/rlisp.rbc --prune-store bin/rlisp.layer
	touch $@
bin/rlisp: bin/rlisp.rbc bin/rlisp.support.layer/.done bin/rlisp.eval.layer/.done bin/rlisp.stdlib.layer/.done bin/rlisp.layer/.done bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(cd "$$(dirname "$$0")" && pwd -P)\nset -- --share "$$d/../share/rlisp" --runtime "$$d/../build" --support "$$d/rlisp.support.layer" "$$@"\nif [ -d "$$d/rlisp.eval.layer" ]; then set -- --eval-support "$$d/rlisp.eval.layer" "$$@"; fi\nif [ -d "$$d/rlisp.stdlib.layer" ]; then set -- --stdlib "$$d/rlisp.stdlib.layer" "$$@"; fi\nif [ -d "$$d/rlisp.layer" ]; then set -- --snapshot "$$d/rlisp.layer" "$$@"; fi\nexec "$$d/runevm" "$$d/rlisp.rbc" "$$@"\n' > $@
	chmod +x $@
check-tools: bin/rlisp

# ---------------------------------------------------------------- runeffi
# Runeffi is an SML program. Header processing is an explicit command and
# never an action executed from the .build language.
.PHONY: runeffi runeffi-host-builds ffi check-ffi-generated
runeffi: bin/runeffi
bin/runeffi.rbc: $(RUNE) $(SOURCES_FFI) src/main/runeffi-rune-main.sml
	@mkdir -p bin
	$(RUNE) -o $@ $(SOURCES_FFI) src/main/runeffi-rune-main.sml
bin/runeffi: bin/runeffi.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" "$$d/runeffi.rbc" "$$@"\n' > $@
	chmod +x $@
bin/runeffi-mlton.bin: $(BUILDGEN) $(SOURCES_FFI) src/main/runeffi-mlton-main.sml | build/.doctor-mlton
	@mkdir -p bin
	$(MLTON) -output $@ build/runeffi.mlb
bin/runeffi-mlton: bin/runeffi-mlton.bin Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runeffi-mlton.bin" "$$@"\n' > $@
	chmod +x $@
bin/runeffi-polyml.bin: $(BUILDGEN) $(SOURCES_FFI) src/main/runeffi-polyml-main.sml | build/.doctor-polyml
	@mkdir -p bin
	$(POLYC) -o $@ build/runeffi-polyml-build.sml
bin/runeffi-polyml: bin/runeffi-polyml.bin Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runeffi-polyml.bin" -H $(POLYML_HEAP) "$$@"\n' > $@
	chmod +x $@
runeffi-host-builds: bin/runeffi-mlton bin/runeffi-polyml
FFI_CONFIG ?= tests/ffi/generator/scalars.ffi
FFI_TARGET ?= ffi/targets/linux-x86_64.json
FFI_OUT ?= build/ffi-generated/scalars
FFI_OPTIONS ?=
ffi: bin/runeffi
	bin/runeffi generate --config $(FFI_CONFIG) --target $(FFI_TARGET) --out $(FFI_OUT) $(FFI_OPTIONS)
check-ffi-generated: bin/runeffi
	bin/runeffi check --config $(FFI_CONFIG) --target $(FFI_TARGET) --out $(FFI_OUT) $(FFI_OPTIONS)
FFI_GENERATOR_CHECK_SRCS := tests/runner/sh.sml tests/runner/hosts.sml tests/runner/children.sml tests/runner/windowsdir.sml tests/ffi/generator-check.sml
check-tools: bin/runeffi bin/rune-ffi-generator-check
bin/rune-ffi-generator-check.rbc: $(RUNE) $(FFI_GENERATOR_CHECK_SRCS) FORCE
	$(RUNE) --library test/runner --library json $(FFI_GENERATOR_CHECK_SRCS) -o $@
bin/rune-ffi-generator-check: bin/rune-ffi-generator-check.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-ffi-generator-check.rbc" "$$@"\n' > $@
	chmod +x $@
.PHONY: test-ffi-generator test-ffi-generator-hosts test-ffi-generator-windows
test-ffi-generator: $(RUNE) vm bin/runeffi bin/rune-ffi-generator-check bin/rune-test
	$(RUNE_TEST) --tier test-ffi-generator
test-ffi-generator-windows: $(RUNE) windows bin/runeffi bin/rune-ffi-generator-check bin/rune-windows bin/rune-test
	$(RUNE_TEST) --tier test-ffi-generator-windows
test-ffi-generator-hosts: $(RUNE) vm bin/runeffi bin/rune-ffi-generator-check bin/rune-test
	$(RUNE_TEST) --tier test-ffi-generator-hosts

# Explicit measurements, kept outside correctness checks and their budgets.
FFI_PERF_OUT ?= tests/out/ffi-performance
FFI_PERF_ITERATIONS ?= 10000
FFI_PERF_SAMPLES ?= 5
FFI_PERF_MODE ?= off
FFI_PERF_SRCS := tests/runner/sh.sml tests/runner/children.sml tests/ffi/performance-model.sml tests/ffi/performance-check.sml
bin/rune-ffi-performance.rbc: $(RUNE) $(FFI_PERF_SRCS) FORCE
	$(RUNE) --library test/runner --library json --library binary --library digest $(FFI_PERF_SRCS) -o $@
bin/rune-ffi-performance: bin/rune-ffi-performance.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" "$$d/rune-ffi-performance.rbc" "$$@"\n' > $@
	chmod +x $@
.PHONY: ffi-performance
ffi-performance: $(RUNE) vm bin/rune-ffi-performance FORCE
	FFI_PERF_MODE='$(FFI_PERF_MODE)' bin/rune-ffi-performance '$(FFI_PERF_OUT)' '$(FFI_PERF_ITERATIONS)' '$(FFI_PERF_SAMPLES)'

.PHONY: test-ffi-performance-model
test-ffi-performance-model: $(RUNE) vm FORCE
	$(RUNE) --library json --library test/unit tests/ffi/performance-model.sml tests/ffi/performance-model-tests.sml -o build/ffi-performance-model.rbc
	$(RUNEVM_REGISTER) build/ffi-performance-model.rbc

# ---------------------------------------------------------------- VM
vm: bin/runevm-stack bin/runevm

build/librune/%.o: runtime/%.c $(RT_HDRS) build/foreign-selected | build/.doctor-vm
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) $(RT_INC) $(FFI_FLAGS) -c -o $@ $<
build/librune/prims.o: runtime/version.h

# Publish metadata atomically: a nested test build can overlap a read.
define foreign_metadata
	@set -e; rune_ffi_meta=$$(mktemp $(1).XXXXXX); \
	printf '%s\n' '$(2)' > "$$rune_ffi_meta"; \
	if cmp -s "$$rune_ffi_meta" $(1); then rm -f "$$rune_ffi_meta"; else mv -f "$$rune_ffi_meta" $(1); fi
endef
.PHONY: foreign-select
foreign-select:
	@mkdir -p build
	$(call foreign_metadata,build/foreign-selected,$(CC) $(CFLAGS) $(FFI_FLAGS) $(FFI_LIBS))
build/foreign-selected: foreign-select
	@:

build/librune.a: $(RT_OBJS)
	rm -f $@
	$(AR) rcs $@ $(RT_OBJS)

bin/runevm-stack: runtime/main.c runtime/stack/interp.c $(COPIES_SRCS) build/librune.a $(VM_HDRS) | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) $(RT_INC) -o $@ runtime/main.c runtime/stack/interp.c $(COPIES_SRCS) build/librune.a $(VM_LIBS)

# runtime/register's first loop (docs/plans/middle-end.md, M5): the register bytecode,
# on the runtime of runevm-stack. Its own instruction set's part (runtime/register/isa_regs.c)
# is linked before build/librune.a, whose runtime/stack/isa_stack.c it takes the place of.
NEW_HDRS := runtime/register/regvm.h runtime/register/live.h runtime/register/regops.h runtime/register/reg_cases.h runtime/register/reg_labels.h runtime/register/reg_loop.h runtime/register/reg_words.h runtime/register/loop_words.h runtime/register/fastprim.h runtime/register/jit.h runtime/register/jit/x64.h runtime/register/jit/masm.h runtime/register/jit/divplan.h runtime/register/jit/compile.h runtime/register/jit_emit.h runtime/register/jit_cases.h
# RUNE_JIT=0 builds it without the JIT (docs/plans/jit.md): the
# interpreter alone, which refuses --jit.
RUNE_JIT ?= 1
# Two encoders of the same JIT. The x86-64 one also provides as_* where
# the JIT does not run (JIT_TARGET is not 2: a 32-bit x86, PowerPC), so
# those cross VMs link it. A native aarch64 Linux build is the aarch64
# encoder, the same sources as the cross VM bin/runevm-aarch64.
JIT_SRCS_X64 := runtime/register/jit.c runtime/register/jit/x64.c runtime/register/jit/asm_x64.c runtime/register/jit/masm.c runtime/register/jit/compile.c runtime/register/jit/emit.c runtime/register/jit/dump.c
JIT_SRCS_A64 := runtime/register/jit.c runtime/register/jit/a64.c runtime/register/jit/asm_a64.c runtime/register/jit/masm.c runtime/register/jit/compile.c runtime/register/jit/emit.c runtime/register/jit/dump.c
HOST_AARCH64 := $(shell [ "$$(uname -s) $$(uname -m)" = "Linux aarch64" ] && echo yes)
JIT_SRCS := $(if $(filter yes,$(HOST_AARCH64)),$(JIT_SRCS_A64),$(JIT_SRCS_X64))
JIT_HDRS := runtime/register/jit.h runtime/register/jit/x64.h runtime/register/jit/asm.h runtime/register/jit/masm.h runtime/register/jit/compile.h runtime/register/jit_emit.h runtime/register/jit_cases.h
# the loader of lib/native's images, which jit.c includes (M13 of the ir-and-optimization roadmap)
JIT_HDRS += runtime/register/jit/aot.c runtime/register/jit/native_layout.h
JIT_HDRS += $(if $(filter yes,$(HOST_AARCH64)),runtime/register/jit/a64.h)
NEW_LOOP := runtime/main.c $(COPIES_SRCS) runtime/register/interp.c runtime/register/debug_loop.c runtime/register/slice_loop.c runtime/register/many_loop.c runtime/register/isa_regs.c runtime/register/live.c $(JIT_SRCS)
# The C library comes first of the libraries, as in a native executable
# (scripts/native-link.sh): the loader looks for each import in them in their
# order.
bin/runevm: $(NEW_LOOP) $(GMP_DIR)/intinf.o build/gmp/selected build/librune.a $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) bin/rune-build | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) $(RT_INC) -o $@ $(NEW_LOOP) $(GMP_DIR)/intinf.o build/librune.a -lc $(GMP_LDLIBS) $(VM_LIBS)
	bin/rune-build record-vm-build --vm $@ --cc '$(CC)' --cflags='$(CFLAGS) $(FFI_FLAGS) -DRUNE_JIT=$(RUNE_JIT)' \
	  --ldlibs='$(VM_LIBS)' --ffi-prefix='$(FFI_PREFIX)' --config $(GMP_DIR) --out build/gmp/native-build.json --sources $(NEW_SRCS) --headers $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS)

bin/runevm-sml: $(NEW_LOOP) build/librune.a $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) | build/.doctor-vm
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) $(RT_INC) -o $@ $(NEW_LOOP) build/librune.a $(VM_LIBS)

# What a native executable is linked with (rune --native -o PROG; lib/native,
# docs/native.md, Native executables; ir-and-optimization M15, M16):
# bin/runevm as an archive, build/librunevm.a -- runtime/main.c built as the
# main of a program linked in (RUNE_EMBEDDED), the register VM's loop and
# JIT, GMP's arithmetic, the runtime of build/librune.a but the stack's
# instruction set and the arithmetic without GMP, the entry point
# (runtime/native/start.c) and what the VM links statically -- and
# build/native-link.txt, the libraries it needs and what it imports of each
# (scripts/native-link.sh), so that the compiler links an executable with
# lib/link from the two alone: no C compiler, assembler or linker is run and
# no C development file read. For Linux on x86-64. Its objects are compiled
# apart from the VMs': position-independent and reaching what is not theirs
# through the global offset table alone (-fPIC -fno-plt), which lib/link
# undoes for what the archive defines; the VM's own names hidden, so that the
# compiler may inline and call them directly; its thread-local variables
# at their places in the executable; and marked for the shadow stack, which the
# native code and the JIT's keep to (docs/native.md), not for tracked indirect
# branches, which they do not.
EXE_FLAGS := -fPIC -fno-plt -fvisibility=hidden -ftls-model=local-exec -fcf-protection=return
EXE_SRCS := runtime/main.c runtime/native/start.c runtime/register/interp.c runtime/register/debug_loop.c runtime/register/slice_loop.c runtime/register/many_loop.c \
            runtime/register/isa_regs.c runtime/register/live.c $(JIT_SRCS) \
            $(filter-out runtime/stack/isa_stack.c,$(RT_SRCS)) $(filter-out runtime/copies.c,$(COPIES_SRCS)) runtime/sys/sys_$(SYS).c
EXE_OBJS := $(patsubst runtime/%.c,build/librunevm/%.o,$(EXE_SRCS))
build/librunevm/main.o: EXE_FLAGS += -DRUNE_EMBEDDED=1
build/librunevm/%.o: runtime/%.c $(RT_HDRS) $(NEW_HDRS) $(JIT_HDRS) build/foreign-selected build/gmp/selected $(GMP_DIR)/config.mk | build/.doctor-vm
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) $(EXE_FLAGS) -DRUNE_JIT=$(RUNE_JIT) $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -c -o $@ $<
build/librunevm/main.o build/librunevm/prims.o: runtime/version.h
build/librunevm/foreign.o: $(FFI_INPUTS)
# The archive's recipe and the table's, which AArch64's and make dist's take
# too: $(1) the compiler, $(2) the libraries.
define librunevm-a
rm -f $@
$(AR) rcs $@ $(filter %.o,$^)
sh scripts/native-link.sh --static '$(1)' $(2) | while read -r a; do \
  printf 'open %s\naddlib %s\nsave\nend\n' $@ "$$a" | $(AR) -M || exit 1; done
endef
define native-link-txt
sh scripts/native-link.sh '$(1)' $< $(2) > $@.tmp
mv $@.tmp $@
endef
build/librunevm.a: $(EXE_OBJS) scripts/native-link.sh
	$(call librunevm-a,$(CC),$(GMP_LDLIBS) $(VM_LIBS))
build/native-link.txt: build/librunevm.a scripts/native-link.sh
	$(call native-link-txt,$(CC),$(GMP_LDLIBS) $(VM_LIBS))
.PHONY: native-runtime
native-runtime: build/librunevm.a build/native-link.txt

vm-asan: bin/runevm-stack-asan bin/runevm-asan

# The language suite on runtime/register built with the sanitizers (not part of make
# check; run for every change to runtime/register, as the ASan runevm-stack is for the VM).
test-register-asan: bin/runevm-asan $(RUNE) bin/rune-test
	$(RUNE_TEST) --tier test-register-asan

bin/runevm-stack-asan: build/foreign-selected $(VM_SRCS) $(VM_HDRS) | build/.doctor-asan
	@mkdir -p bin
	$(CC) -std=c17 -g -O1 -Wall -Wextra -fsanitize=address,undefined -fno-omit-frame-pointer $(RT_INC) $(FFI_FLAGS) -o $@ $(VM_SRCS) $(VM_LIBS)

# runtime/register with the sanitizers: its loop, its instruction set's part, and the
# runtime but for the stack bytecode's part
NEW_SRCS := runtime/main.c $(COPIES_SRCS) runtime/register/interp.c runtime/register/debug_loop.c runtime/register/slice_loop.c runtime/register/many_loop.c runtime/register/isa_regs.c runtime/register/live.c $(JIT_SRCS) $(filter-out runtime/stack/isa_stack.c,$(RT_SRCS)) runtime/sys/sys_$(SYS).c
# The x86-64 encoder, including where it is only the stub for a machine
# the JIT does not target. Independent of the host, unlike NEW_SRCS.
NEW_SRCS_X64 := runtime/main.c $(COPIES_SRCS) runtime/register/interp.c runtime/register/debug_loop.c runtime/register/slice_loop.c runtime/register/many_loop.c runtime/register/isa_regs.c runtime/register/live.c $(JIT_SRCS_X64) $(filter-out runtime/stack/isa_stack.c,$(RT_SRCS)) runtime/sys/sys_$(SYS).c
bin/runevm-asan: build/foreign-selected $(NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(GMP_DIR)/config.mk build/gmp/selected | build/.doctor-asan
	@mkdir -p bin
	$(CC) -std=c17 -g -O1 -Wall -Wextra -fsanitize=address,undefined -fno-omit-frame-pointer $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -o $@ $(NEW_SRCS) $(GMP_LDLIBS) $(VM_LIBS)

# The register VM under ThreadSanitizer (docs/testing.md, Tests of the concurrent
# runtime): clang's, whose report of a race names both accesses, the threads
# and their stacks. It instruments the runtime's C, not GMP nor what the JIT
# makes. It reserves terabytes of address space, so nothing runs it under a
# limit on that; -O1 as its manual asks. In objects, since bin/runevm-tsan-race
# is the same VM with a race planted in it (tests/concurrency/planted_race.c):
# what says that a clean run means something. Neither is part of make check.
ASAN_CFLAGS := -std=c17 -g -O1 -Wall -Wextra -fsanitize=address,undefined -fno-omit-frame-pointer
IO_TEST_RT := $(IO_SRCS) runtime/sys/threads_$(SYS).c runtime/sys/sys_$(SYS).c
IO_LATE_RT := tests/runtime/io_late.c $(filter-out runtime/sys/io_$(SYS).c,$(IO_TEST_RT))
TSAN_CC ?= clang
TSAN_CFLAGS := -std=c17 -g -O1 -Wall -Wextra -fsanitize=thread -fno-omit-frame-pointer -pthread
TSAN_OBJS = $(patsubst runtime/%.c,build/tsan/%.o,$(NEW_SRCS))
.PHONY: vm-tsan test-tsan
vm-tsan: bin/runevm-tsan bin/runevm-tsan-race build/heap_test-tsan build/cells_test-tsan build/stop_test-tsan build/collectors_test-tsan build/io_test-tsan
vm-tsan: build/scheduler_test-tsan
test-tsan: vm-tsan $(RUNE) bin/rune-test
	$(RUNE_TEST) --tier test-tsan
build/tsan/%.o: runtime/%.c $(RT_HDRS) $(NEW_HDRS) $(JIT_HDRS) build/foreign-selected build/gmp/selected $(GMP_DIR)/config.mk Makefile | build/.doctor-tsan
	@mkdir -p $(dir $@)
	$(TSAN_CC) $(TSAN_CFLAGS) $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -c -o $@ $<
build/tsan/main.o build/tsan/prims.o: runtime/version.h
build/tsan/foreign.o: $(FFI_INPUTS)
build/tsan/planted_race.o: tests/concurrency/planted_race.c $(RT_HDRS) Makefile | build/.doctor-tsan
	@mkdir -p $(dir $@)
	$(TSAN_CC) $(TSAN_CFLAGS) $(RT_INC) -c -o $@ $<
# the C tests of the heap and of a field that threads share
# (tests/runtime/heap_test.c, cells_test.c), on the runtime as it is there,
# with the threads of --copies
build/tsan/heap_test.o build/tsan/cells_test.o: build/tsan/%.o: tests/runtime/%.c $(RT_HDRS) Makefile | build/.doctor-tsan
	@mkdir -p $(dir $@)
	$(TSAN_CC) $(TSAN_CFLAGS) $(RT_INC) -c -o $@ $<
build/heap_test-tsan build/cells_test-tsan: build/%-tsan: build/tsan/%.o $(patsubst runtime/%.c,build/tsan/%.o,$(RT_SRCS) $(IO_SRCS) runtime/sys/threads_$(SYS).c runtime/sys/sys_$(SYS).c)
	$(TSAN_CC) $(TSAN_CFLAGS) -o $@ $^ $(GMP_LDLIBS) $(VM_LIBS)
# those of the stop and of the collections by several, whose world.c, fiber.c
# and collectors have their places
TSAN_PLACES := runtime/world.c runtime/fiber.c runtime/gc/collectors.c runtime/gc/minor_many.c runtime/gc/mark_many.c runtime/gc/beside.c
build/tsan/stop_test.o build/tsan/collectors_test.o: build/tsan/%.o: tests/runtime/%.c $(RT_HDRS) Makefile | build/.doctor-tsan
	@mkdir -p $(dir $@)
	$(TSAN_CC) $(TSAN_CFLAGS) -DRUNE_PLACES $(RT_INC) -c -o $@ $<
$(TSAN_PLACES:runtime/%.c=build/tsan/%-places.o): build/tsan/%-places.o: runtime/%.c $(RT_HDRS) Makefile | build/.doctor-tsan
	@mkdir -p $(dir $@)
	$(TSAN_CC) $(TSAN_CFLAGS) -DRUNE_PLACES $(RT_INC) -c -o $@ $<
build/stop_test-tsan build/collectors_test-tsan: build/%-tsan: build/tsan/%.o $(TSAN_PLACES:runtime/%.c=build/tsan/%-places.o) $(patsubst runtime/%.c,build/tsan/%.o,$(filter-out $(TSAN_PLACES),$(RT_SRCS)) $(IO_SRCS) runtime/sys/threads_$(SYS).c runtime/sys/sys_$(SYS).c)
	$(TSAN_CC) $(TSAN_CFLAGS) -o $@ $^ $(GMP_LDLIBS) $(VM_LIBS)
# and that of operations that wait (tests/runtime/io_test.c)
build/tsan/io_test.o: tests/runtime/io_test.c $(RT_HDRS) Makefile | build/.doctor-tsan
	@mkdir -p $(dir $@)
	$(TSAN_CC) $(TSAN_CFLAGS) $(RT_INC) -c -o $@ $<
build/tsan/io_late.o: tests/runtime/io_late.c runtime/sys/io_$(SYS).c $(RT_HDRS) Makefile | build/.doctor-tsan
	@mkdir -p $(dir $@)
	$(TSAN_CC) $(TSAN_CFLAGS) $(RT_INC) -c -o $@ $<
build/io_test-tsan: build/tsan/io_test.o build/tsan/io_late.o $(patsubst runtime/%.c,build/tsan/%.o,$(filter runtime/%,$(IO_LATE_RT)))
	$(TSAN_CC) $(TSAN_CFLAGS) -o $@ $^ $(VM_LIBS)
bin/runevm-tsan: $(TSAN_OBJS)
	@mkdir -p bin
	$(TSAN_CC) $(TSAN_CFLAGS) -o $@ $(TSAN_OBJS) $(GMP_LDLIBS) $(VM_LIBS)
bin/runevm-tsan-race: $(TSAN_OBJS) build/tsan/planted_race.o
	@mkdir -p bin
	$(TSAN_CC) $(TSAN_CFLAGS) -Wl,--wrap=vm_run -o $@ $^ $(GMP_LDLIBS) $(VM_LIBS)
# The register VM of a seeded fault (tests/concurrency/mutants.tsv, docs/testing.md,
# Mutants of the runtime), which bin/rune-test makes: from the sources in
# $(MUTANT)/runtime, a copy with one edit of it. mutant-compiles is the
# compiler's word alone on the sources MUTANT_SRCS names.
ifdef MUTANT
MUTANT_FLAGS = -I$(MUTANT)/runtime $(GMP_FLAGS) $(FFI_FLAGS)
MUTANT_SRCS ?= $(NEW_SRCS)
.PHONY: mutant-compiles
mutant-compiles:
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) $(MUTANT_FLAGS) -fsyntax-only $(addprefix $(MUTANT)/,$(MUTANT_SRCS))
$(MUTANT)/runevm:
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) $(MUTANT_FLAGS) -o $@ $(addprefix $(MUTANT)/,$(NEW_SRCS)) $(GMP_LDLIBS) $(VM_LIBS)
$(MUTANT)/runevm-knob:
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) -DRUNE_PLACES $(MUTANT_FLAGS) -o $@ tests/runtime/knob.c $(addprefix $(MUTANT)/,$(NEW_SRCS)) $(GMP_LDLIBS) $(VM_LIBS)
$(MUTANT)/stop_test $(MUTANT)/collectors_test: $(MUTANT)/%:
	$(CC) $(CFLAGS) -DRUNE_PLACES -I$(MUTANT)/runtime -o $@ tests/runtime/$*.c $(patsubst runtime/%,$(MUTANT)/runtime/%,$(RT_TEST_SRCS)) $(VM_LIBS)
$(MUTANT)/io_test-asan:
	$(CC) $(ASAN_CFLAGS) -I$(MUTANT)/runtime -o $@ tests/runtime/io_test.c $(patsubst runtime/%,$(MUTANT)/runtime/%,$(IO_LATE_RT)) $(VM_LIBS)
$(MUTANT)/io_test-tsan:
	$(TSAN_CC) $(TSAN_CFLAGS) -I$(MUTANT)/runtime -o $@ tests/runtime/io_test.c $(patsubst runtime/%,$(MUTANT)/runtime/%,$(IO_LATE_RT)) $(VM_LIBS)
$(MUTANT)/io_test.exe:
	$(WINCC) $(WINCFLAGS) -I$(MUTANT)/runtime -o $@ tests/runtime/io_test.c $(patsubst runtime/%,$(MUTANT)/runtime/%,$(filter runtime/%,$(IO_TEST_WIN))) -static $(WIN_LIBS)
$(MUTANT)/scheduler_test:
	$(CC) $(CFLAGS) -I$(MUTANT)/runtime -o $@ $(patsubst runtime/%,$(MUTANT)/runtime/%,$(SCHEDULER_TEST)) $(VM_LIBS)
$(MUTANT)/runevm-asan:
	$(CC) $(ASAN_CFLAGS) $(MUTANT_FLAGS) -o $@ $(addprefix $(MUTANT)/,$(NEW_SRCS)) $(GMP_LDLIBS) $(VM_LIBS)
$(MUTANT)/runevm-tsan:
	$(TSAN_CC) $(TSAN_CFLAGS) $(MUTANT_FLAGS) -o $@ $(addprefix $(MUTANT)/,$(NEW_SRCS)) $(GMP_LDLIBS) $(VM_LIBS)
endif

# The loops of both VMs as a C compiler without computed goto has them, a
# switch in a loop, in C99 (docs/building.md, Prerequisites): the campaign's
# loop-switch/* runs a few programs on them, which no other build enters.
bin/runevm-switch: build/foreign-selected $(NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) $(GMP_DIR)/config.mk build/gmp/selected | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -std=c99 -DRUNE_SWITCH -DRUNE_JIT=$(RUNE_JIT) $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -o $@ $(NEW_SRCS) $(GMP_LDLIBS) $(VM_LIBS)
bin/runevm-stack-switch: build/foreign-selected $(VM_SRCS) $(VM_HDRS) | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -std=c99 -DRUNE_SWITCH $(RT_INC) $(FFI_FLAGS) -o $@ $(VM_SRCS) $(VM_LIBS)

# The word's switches (docs/plans/heap-layout.md, D2 and D3), each a VM of its
# own for measurements: ints and words that keep 64 bits (D2 A; a compiler
# given --int-bits=64 makes its bytecode), and every real in a box (D3 B).
# Not part of make check.
bin/runevm-int64: build/foreign-selected $(NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) $(GMP_DIR)/config.mk build/gmp/selected | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) -DRUNE_INT64 $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -o $@ $(NEW_SRCS) $(GMP_LDLIBS) $(VM_LIBS)
# The JIT on the first (tests/register/int64-box-home.sml), at every tier,
# and with raw homes: a word past 63 bits is a box, which a home that holds
# the word must not keep across a collection; division by a constant on
# dividends of 64 bits (tests/lang/rt.div_constant.sml); and a box at a
# SWITCHINT and a SWITCHWORD, which goes past the table
# (tests/register/int64-switch.sml, big-adts F3). The tier test-int64, whose
# tests of the first VM are in the level campaign too.
test-int64: bin/runevm-int64 bin/runevm-rawhomes $(RUNE) bin/rune-test
	$(RUNE_TEST) --tier test-int64
bin/runevm-realboxed: build/foreign-selected $(NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) $(GMP_DIR)/config.mk build/gmp/selected | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) -DRUNE_REAL_BOXED $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -o $@ $(NEW_SRCS) $(GMP_LDLIBS) $(VM_LIBS)
# D2 A with tier 2's homes of ints and words holding the 64 bits (D5 A as the
# roadmap states it): faster where words pass 63 bits, slower where a small
# int crosses a slot at every call.
bin/runevm-rawhomes: build/foreign-selected $(NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) $(GMP_DIR)/config.mk build/gmp/selected | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) -DRUNE_INT64 -DRUNE_RAW_HOMES $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -o $@ $(NEW_SRCS) $(GMP_LDLIBS) $(VM_LIBS)
# The hooks for the collector to come (docs/plans/heap-layout.md, M7), each a
# VM of its own to test or to measure with: the collector sets four bits of
# the header's second byte on every object it copies, and whoever reads the
# header's first word leaves them out;
# and the barrier marks a card at every store into an object that exists.
bin/runevm-gcbits: build/foreign-selected $(NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) $(GMP_DIR)/config.mk build/gmp/selected | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) -DRUNE_GC_BITS $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -o $@ $(NEW_SRCS) $(GMP_LDLIBS) $(VM_LIBS)
# whose workers are held up at random at the places of the protocols between them (tests/runtime/knob.c)
bin/runevm-knob: build/foreign-selected tests/runtime/knob.c $(NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) $(GMP_DIR)/config.mk build/gmp/selected | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) -DRUNE_PLACES $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -o $@ tests/runtime/knob.c $(NEW_SRCS) $(GMP_LDLIBS) $(VM_LIBS)
bin/runevm-cards: build/foreign-selected $(NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) $(GMP_DIR)/config.mk build/gmp/selected | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) -DRUNE_BARRIER_CARDS $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -o $@ $(NEW_SRCS) $(GMP_LDLIBS) $(VM_LIBS)
# The length escape's test (the lifting-limits roadmap's M6; runtime/value.h,
# LEN_ESCAPE): every object of 2^21 elements or bytes or more takes the escape,
# its length in its huge chunk's header, so that tests/lang's ways of these VMs
# (tests/runner/lang.sml, test-heap) reach every site that reads a length past
# 32 bits at 2 MiB, on every engine and collector.
bin/runevm-escape: build/foreign-selected $(NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) $(GMP_DIR)/config.mk build/gmp/selected | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) -DLEN_ESCAPE=0x200000 $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -o $@ $(NEW_SRCS) $(GMP_LDLIBS) $(VM_LIBS)
bin/runevm-stack-escape: build/foreign-selected $(VM_SRCS) $(VM_HDRS) | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -DLEN_ESCAPE=0x200000 $(RT_INC) $(FFI_FLAGS) -o $@ $(VM_SRCS) $(VM_LIBS)
# The instrument of docs/plans/performance-64bit.md's experiments 1 and 5
# (x86-64): compiled code counts every conversion between a raw number in a
# home and its word, by the instruction that makes it; runevm-conv
# --jit-stats prints the table.
bin/runevm-conv: build/foreign-selected $(NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) $(GMP_DIR)/config.mk build/gmp/selected | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) -DRUNE_JIT_CONV $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -o $@ $(NEW_SRCS) $(GMP_LDLIBS) $(VM_LIBS)

# The census VM (docs/census.md; docs/plans/heap-layout.md, M1, and
# docs/plans/garbage-collector-v2.md, M1): runtime/register's loop on the runtime
# with -DRUNE_CENSUS, which enables the hooks of runtime/census/census.h. It
# interprets everything (the JIT allocates in line) and prints the stock VM's
# --count line, which tests/runner/heapchecks.sml checks.
CENSUS_SRCS := $(NEW_SRCS) runtime/census/census.c runtime/census/census_static.c
vm-census: bin/runevm-census
bin/runevm-census: build/foreign-selected $(CENSUS_SRCS) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) runtime/census/census.h runtime/census/layouts.h $(GMP_DIR)/config.mk build/gmp/selected | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -DRUNE_JIT=1 -DRUNE_CENSUS $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -o $@ $(CENSUS_SRCS) $(GMP_LDLIBS) $(VM_LIBS)

# The census VM against the stock one on a small program: the same --count
# line, every byte and object in census.txt, the trace's own consistency
# (the SML reader in tests/runner/tracecheck.sml), summary and static modes.
# Part of make check, with no NumPy requirement.
test-census: bin/runevm-census bin/runevm $(RUNE) bin/rune-test bin/rune-heap-check
	$(RUNE_TEST) --tier test-census

# The heap-layout tools (docs/plans/heap-layout.md, M2): the trace-driven
# simulator bin/heapsim and its synthetic-trace generator bin/heapsim-gen
# (tools/heapsim), and the layout harness (tests/layouts). check-heapsim
# runs the simulator's unit tests against the generator and holds its copier
# model to the stock VM's --stats on two small workloads that collect
# (their census traces made on the way); check-layouts builds the harness with $(CC) and
# checks that every kernel's checksum is the same under every layout. The
# second generation's simulator bin/gcsim (docs/plans/garbage-collector-v2.md,
# *The simulator*; tools/heapsim/README.md): check-gcsim holds its models to
# traces whose answers are known in closed form, and to bin/heapsim's
# copier, nursery and sticky models. check-heapsim and check-gcsim are in
# make check (the level milestone), check-layouts in the tag check (the
# level campaign).
bin/heapsim: tools/heapsim/sim.c runtime/census/layouts.h | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tools/heapsim/sim.c -lm
bin/heapsim-gen: tools/heapsim/gen.c runtime/census/layouts.h | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tools/heapsim/gen.c -lm
bin/gcsim: tools/heapsim/gcsim.c runtime/census/layouts.h | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tools/heapsim/gcsim.c -lm
heapsim: bin/heapsim bin/heapsim-gen bin/gcsim
# The machine as the runtime knows it (runtime/topology.h), printed: this
# one, a copied system or a recording (tools/topology; docs/runtime.md, The
# machine), with the runtime's own reader and nothing else of it.
TOPOLOGY_SRCS := tools/topology/main.c tools/topology/recording.c runtime/topology.c runtime/sys/sysfs.c
TOPOLOGY_HDRS := tools/topology/recording.h runtime/topology.h runtime/sys/sys.h runtime/sys/glibc_floor.h
bin/rune-topology: $(TOPOLOGY_SRCS) $(TOPOLOGY_HDRS) $(SYS_ALONE) | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) $(RT_INC) -o $@ $(TOPOLOGY_SRCS) $(SYS_ALONE) $(SYS_ALONE_LIBS)
bin/rune-topology.exe: $(TOPOLOGY_SRCS) $(TOPOLOGY_HDRS) runtime/sys/sys_win.c runtime/sys/sys_win.h | build/.doctor-windows
	@mkdir -p bin
	$(WINCC) $(WINCFLAGS) $(RT_INC) -o $@ $(TOPOLOGY_SRCS) runtime/sys/sys_win.c $(WIN_LIBS)
# The census of the validation is taken every 8192 instructions, in traces
# of its own: at bin/rune-measure census's 32768 the lower band of compile-sigs
# missed a collection that the stock VM made at 4 MiB, where the live data
# crossed its trigger between two samples (2026-10-11, when Position and
# SysWord became types of their own and the workload grew a little).
check-heapsim: heapsim bin/runevm-census bin/runevm $(RUNE) bin/rune.rbc bin/rune-test bin/rune-heap-check
	$(RUNE_TEST) --tier check-heapsim
check-gcsim: heapsim bin/rune-test bin/rune-heap-check
	$(RUNE_TEST) --tier check-gcsim
check-layouts: bin/rune-test bin/rune-heap-check
	$(RUNE_TEST) --tier check-layouts

# The collector harness (docs/plans/garbage-collector-v2.md, *The harness*;
# tests/gcbench/README.md): `make gcbench` builds tests/out/gcbench/gcbench
# with $(CC). check-gcbench runs every experiment at tiny sizes with its
# self-checks on (tests/runner/heapchecks.sml: nothing timed,
# no perf needed). The harness is for Linux on x86-64: elsewhere
# check-gcbench says so and does nothing. In the tag check (the level
# campaign); make check runs heap/gcbench/ops of it.
gcbench:
	$(MAKE) --no-print-directory -C tests/gcbench CC=$(CC)
check-gcbench: bin/rune-test bin/rune-heap-check
	$(RUNE_TEST) --tier check-gcbench

# The runtime's sequences as the native back end makes them, their
# signature and the register VM's layout, generated from the JIT's
# macro-assembler run against the SML backend of its assembler
# (runtime/register/jit/templates.c, asm_sml.c; M13 of the
# ir-and-optimization roadmap, R32): `make templates` remakes them after a
# change to masm.c or to a layout; check-templates refuses a stale file.
NATIVE_TEMPLATES_SRCS := runtime/register/jit/templates.c runtime/register/jit/masm.c runtime/register/jit/asm_sml.c
bin/runenative-templates: $(NATIVE_TEMPLATES_SRCS) runtime/register/jit/masm.h runtime/register/jit/asm.h runtime/register/jit/asm_sml.h runtime/register/jit/native_layout.h runtime/native/native_offsets.h $(RT_HDRS) $(NEW_HDRS) | build/.doctor-vm
	@mkdir -p bin
	$(CC) $(CFLAGS) -DRUNE_ASM_SML -DRUNE_JIT=1 $(RT_INC) -o $@ $(NATIVE_TEMPLATES_SRCS)
# The same for the VM where the escape of a length is a small number
# (bin/runevm-escape): the oracle native-escape makes a compiler of them.
bin/runenative-templates-escape: bin/runenative-templates
	$(CC) $(CFLAGS) -DRUNE_ASM_SML -DRUNE_JIT=1 -DLEN_ESCAPE=0x200000 $(RT_INC) -o $@ $(NATIVE_TEMPLATES_SRCS)
templates: bin/runenative-templates
	bin/runenative-templates > lib/native/native_sequences.sml
	bin/runenative-templates --aarch64 > lib/native/native_sequences_a64.sml
	bin/runenative-templates --signature > lib/native/native_sequences_sig.sml
	bin/runenative-templates --layout > lib/native/native_layout.sml
check-templates: bin/runenative-templates bin/rune-test bin/rune-native-check
	$(RUNE_TEST) --tier check-templates

# ---------------------------------------------------------- Windows (apart)
# `make windows` builds the VM for Windows with mingw-w64, for 64 bits
# (bin/runevm-stack.exe) and for 32 bits (bin/runevm-stack32.exe), and `make
# test-windows` runs the language suite, tests/runtime and the Basis Library
# suite (the rune:windows configurations of bin/rune-matrix) on
# both. Neither is part of any other target, and nothing else in the tree
# depends on runtime/sys/sys_win.c: the toolchain is only on a machine that has it,
# and running the result needs Windows, or WSL, which starts an .exe for
# you. The library, the compiler and the bytecode are the same as
# everywhere else -- only the VM differs -- so the suites are compiled with
# the ordinary bin/rune and run on each VM.
#
# The 32-bit VM computes with SSE2 as the 64-bit one does (x87 arithmetic
# rounds differently) and is linked large-address-aware, which gives it
# 4 GiB of address space under 64-bit Windows instead of 2. An .exe that
# imports a DLL of the toolchain rather than of Windows (libwinpthread,
# libgcc_s) would not start without it beside it, so the link is refused.
#
# What the system layer of Windows does and does not do is in the header of
# runtime/sys/sys_win.c; tests/windows-skip.txt lists the programs that need what it
# does not and why, and docs/runtime.md what a program can count on.
WINCC       ?= x86_64-w64-mingw32-gcc
WINCC32     ?= i686-w64-mingw32-gcc
WINCFLAGS   ?= -std=c17 -O2 -Wall -Wextra -D__USE_MINGW_ANSI_STDIO=1
WINCFLAGS32 ?= -msse2 -mfpmath=sse -Wl,--large-address-aware
WIN_SRCS    := runtime/main.c runtime/stack/interp.c $(WIN_COPIES_SRCS) $(RT_SRCS) runtime/sys/sys_win.c
# runtime/register for Windows: its loop and its instruction set's part in place of
# the stack bytecode's (runtime/stack/isa_stack.c), as bin/runevm-asan is built
WIN_NEW_SRCS := runtime/main.c $(WIN_COPIES_SRCS) runtime/register/interp.c runtime/register/debug_loop.c runtime/register/slice_loop.c runtime/register/many_loop.c runtime/register/isa_regs.c runtime/register/live.c $(JIT_SRCS_X64) $(filter-out runtime/stack/isa_stack.c,$(RT_SRCS)) runtime/sys/sys_win.c
WIN_LIBS    := -lws2_32 -ladvapi32 -lshell32 -luser32 -lpsapi -liphlpapi
FFI_WIN64_PREFIX ?= build/deps/libffi-win64/install
FFI_WIN32_PREFIX ?= build/deps/libffi-win32/install
FFI_WIN64_ENABLED := $(if $(filter no,$(FFI)),,$(wildcard $(FFI_WIN64_PREFIX)/include/ffi.h))
FFI_WIN32_ENABLED := $(if $(filter no,$(FFI)),,$(wildcard $(FFI_WIN32_PREFIX)/include/ffi.h))
FFI_WIN64_FLAGS := $(if $(FFI_WIN64_ENABLED),-DRUNE_FFI=1 -I$(FFI_WIN64_PREFIX)/include,-DRUNE_FFI=0)
FFI_WIN32_FLAGS := $(if $(FFI_WIN32_ENABLED),-DRUNE_FFI=1 -I$(FFI_WIN32_PREFIX)/include,-DRUNE_FFI=0)
FFI_WIN64_LIBS := $(if $(FFI_WIN64_ENABLED),$(FFI_WIN64_PREFIX)/lib/libffi.a)
FFI_WIN32_LIBS := $(if $(FFI_WIN32_ENABLED),$(FFI_WIN32_PREFIX)/lib/libffi.a)
.PHONY: foreign-win-select
foreign-win-select:
	@mkdir -p build
	$(call foreign_metadata,build/foreign-win64-selected,$(WINCC) $(WINCFLAGS) $(FFI_WIN64_FLAGS) $(FFI_WIN64_LIBS))
	$(call foreign_metadata,build/foreign-win32-selected,$(WINCC32) $(WINCFLAGS) $(WINCFLAGS32) $(FFI_WIN32_FLAGS) $(FFI_WIN32_LIBS))
build/foreign-win64-selected build/foreign-win32-selected: foreign-win-select
	@:

GMP_CROSS_PREFIX ?= build/deps/gmp
GMP_WIN64_PREFIX ?= $(GMP_CROSS_PREFIX)/windows64
GMP_WIN32_PREFIX ?= $(GMP_CROSS_PREFIX)/windows32
GMP_CROSS_TOOL := bin/rune-build $(BUILDER_NATIVE_SRCS)

.PHONY: gmp-dep-windows
gmp-dep-windows: bin/rune-build
	bin/rune-build build-gmp --prefix '$(GMP_WIN64_PREFIX)' --cc '$(WINCC)' --host x86_64-w64-mingw32 --enable-fat --jobs $(JOBS)
	bin/rune-build build-gmp --prefix '$(GMP_WIN32_PREFIX)' --cc '$(WINCC32)' --host i686-w64-mingw32 --enable-fat --abi 32 --jobs $(JOBS)

# windows_dlls CC: refuse $@ when it imports a DLL whose name starts with lib
define windows_dlls
	bin/rune-build check-windows-imports --cc '$(1)' --vm '$@'
endef

windows: bin/runevm-stack.exe bin/runevm-stack32.exe bin/runevm.exe bin/runevm32.exe

bin/runevm-stack.exe: build/foreign-win64-selected $(FFI_WIN64_LIBS) $(VM_SRCS) $(VM_HDRS) runtime/sys/sys_win.c bin/rune-build | build/.doctor-windows
	@mkdir -p bin
	$(WINCC) $(WINCFLAGS) $(FFI_WIN64_FLAGS) -o $@ $(WIN_SRCS) $(RT_INC) $(WIN_LIBS) $(FFI_WIN64_LIBS)
	$(call windows_dlls,$(WINCC))

bin/runevm-stack32.exe: build/foreign-win32-selected $(FFI_WIN32_LIBS) $(VM_SRCS) $(VM_HDRS) runtime/sys/sys_win.c bin/rune-build | build/.doctor-windows
	@mkdir -p bin
	$(WINCC32) $(WINCFLAGS) $(WINCFLAGS32) $(FFI_WIN32_FLAGS) -o $@ $(WIN_SRCS) $(RT_INC) $(WIN_LIBS) $(FFI_WIN32_LIBS)
	$(call windows_dlls,$(WINCC32))

# share/rune.png, as a resource, so Explorer shows it on the executable.
# windres writes a COFF object of one machine, so the two widths differ.
build/rune.ico: share/rune.png share/rune.ico tools/builder/data/branding.json bin/rune-build
	@mkdir -p build
	bin/rune-build make-dist --write-ico $@

build/runevm.rc: build/rune.ico
	printf '%s\n' '1 ICON "rune.ico"' > $@

build/runevm-x64.o: build/runevm.rc build/rune.ico | build/.doctor-windows
	cd build && $(patsubst %gcc,%windres,$(WINCC)) -O coff -i runevm.rc -o runevm-x64.o

build/runevm-x86.o: build/runevm.rc build/rune.ico | build/.doctor-windows
	cd build && $(patsubst %gcc,%windres,$(WINCC32)) -O coff -i runevm.rc -o runevm-x86.o

bin/runevm.exe: $(WIN_NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(GMP_CROSS_TOOL) build/runevm-x64.o gmp-force | build/.doctor-windows
	bin/rune-build build-gmp-vm --mode '$(GMP)' --prefix '$(GMP_WIN64_PREFIX)' --cc '$(WINCC)' \
	  --cflags='$(WINCFLAGS) $(FFI_WIN64_FLAGS)' --ldlibs='$(WIN_LIBS) $(FFI_WIN64_LIBS)' --config build/gmp/windows64 --out $@ --windows \
	  --objects build/runevm-x64.o \
	  --sources $(WIN_NEW_SRCS) --headers $(VM_HDRS) $(NEW_HDRS) Makefile

bin/runevm32.exe: $(WIN_NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(GMP_CROSS_TOOL) build/runevm-x86.o gmp-force | build/.doctor-windows
	bin/rune-build build-gmp-vm --mode '$(GMP)' --prefix '$(GMP_WIN32_PREFIX)' --cc '$(WINCC32)' \
	  --cflags='$(WINCFLAGS) $(WINCFLAGS32) $(FFI_WIN32_FLAGS)' --ldlibs='$(WIN_LIBS) $(FFI_WIN32_LIBS)' --config build/gmp/windows32 --out $@ --windows \
	  --objects build/runevm-x86.o \
	  --sources $(WIN_NEW_SRCS) --headers $(VM_HDRS) $(NEW_HDRS) Makefile

# What a native executable for Windows is linked with (rune
# --native=x86_64-windows -o PROG; ir-and-optimization M20), in
# build/x86_64-windows: librunevm.a, bin/runevm.exe as an archive, with its
# main that of a program linked in (RUNE_EMBEDDED) and in it the start file
# and the members of mingw-w64's libraries that it needs; and native-link.txt,
# what it imports of Windows' DLLs (scripts/native-link-windows.sh), so that
# the compiler links an executable with lib/link from the two alone, on Linux
# as on Windows. GMP and libffi as bin/runevm.exe has them.
WIN_EXE := build/x86_64-windows
WIN_EXE_OBJS := $(patsubst runtime/%.c,$(WIN_EXE)/librunevm/%.o,$(filter-out runtime/copies.c,$(WIN_NEW_SRCS)))
# (read when a recipe runs, once configure-gmp has written it)
win_exe_gmp = $(shell sed -n 's/^$(1) := //p' $(WIN_EXE)/gmp/config.mk)
$(WIN_EXE)/gmp/config.mk: $(GMP_CROSS_TOOL) $(wildcard $(GMP_WIN64_PREFIX)/include/gmp.h $(GMP_WIN64_PREFIX)/lib/libgmp.a $(GMP_WIN64_PREFIX)/rune-gmp.json) | build/.doctor-windows
	bin/rune-build configure-gmp --mode '$(GMP)' --prefix '$(GMP_WIN64_PREFIX)' --cc '$(WINCC)' --cflags '$(WINCFLAGS)' --out $(WIN_EXE)/gmp
# (the table's recipe, which makes the archive too, touched last, or it would
# be older than what it waits for; make dist's takes it: $(1) GMP's library)
define native-link-windows-txt
rm -f $(@D)/librunevm.a
$(patsubst %gcc,%ar,$(WINCC)) rcsD $(@D)/librunevm.a $(filter %.o,$^)
sh scripts/native-link-windows.sh '$(WINCC)' $(@D)/librunevm.a $(1) $(WIN_LIBS) $(FFI_WIN64_LIBS) > $@.tmp
mv $@.tmp $@
touch $(@D)/librunevm.a
endef
$(WIN_EXE)/librunevm/main.o: WINCFLAGS += -DRUNE_EMBEDDED=1
$(WIN_EXE)/librunevm/%.o: runtime/%.c $(RT_HDRS) $(NEW_HDRS) $(JIT_HDRS) build/foreign-win64-selected $(WIN_EXE)/gmp/config.mk | build/.doctor-windows
	@mkdir -p $(dir $@)
	$(WINCC) $(WINCFLAGS) -DRUNE_JIT=1 $(RT_INC) $(call win_exe_gmp,GMP_CPPFLAGS) -include $(WIN_EXE)/gmp/config.h $(FFI_WIN64_FLAGS) -c -o $@ $<
$(WIN_EXE)/librunevm/main.o $(WIN_EXE)/librunevm/prims.o: runtime/version.h
$(WIN_EXE)/native-link.txt: $(WIN_EXE_OBJS) $(FFI_WIN64_LIBS) scripts/native-link-windows.sh
	$(call native-link-windows-txt,$(call win_exe_gmp,GMP_LDLIBS))
$(WIN_EXE)/librunevm.a: $(WIN_EXE)/native-link.txt ;
.PHONY: native-runtime-windows
native-runtime-windows: $(WIN_EXE)/librunevm.a $(WIN_EXE)/native-link.txt

# The suites on the Windows VMs of both bytecodes: the stack one compiled
# by bin/rune-stack, the register one by bin/rune, each on its two VMs
# (bin/rune-windows), then the Basis Library suite on all four; then the
# REPL on a console, its debug adapter, and its Jupyter kernel where Windows
# has a Python.
# The runtime/register VMs run with every function given to the JIT (RUNEVM_JIT,
# which WSLENV passes to a program of Windows), so that the JIT's Windows
# convention is what the suites test there.
.PHONY: test-windows-text
test-windows-text: bin/rune-test bin/rune-windows windows $(RUNE) bin/rune.rbc bin/rune.stack.rbc
	RUNE=$(RUNE) WINCC='$(WINCC)' WINCC32='$(WINCC32)' $(RUNE_TEST) --tier test-windows-text

test-windows: bin/rune-matrix bin/rune-test bin/rune-windows bin/rune-protocol-check bin/rune-terminal windows vm $(RUNE) bin/rune.rbc bin/rune.stack.rbc bin/rune-repl bin/rune-repl.cmd bin/rune-dap bin/rune-kernel \
              bin/rune-scenarios bin/rune-ffi-check bin/runeffi bin/rune-win32-check
	RUNE=$(RUNE) WINCC='$(WINCC)' WINCC32='$(WINCC32)' $(RUNE_TEST) --tier test-windows
	WSLENV=RUNEVM_INTINF:RUNEVM_JIT:$$WSLENV RUNEVM_JIT=all RUNE=$(abspath $(RUNE_STACK)) bin/rune-matrix -j $(JOBS) --configs windows
	bin/rune-protocol-check dap --windows
	bin/rune-protocol-check kernel --windows

# ------------------------------------------------------------- portability
# The VM on machines this one is not: a 32-bit x86, where a pointer is four
# bytes, and a 64-bit PowerPC, where a number is the other way round. Both
# are Linux, so only the VM differs -- the bytecode is the same file -- and
# the point is what they do not share with the machine that built them: the
# width of a pointer, the alignment an ABI gives an int64_t, and the order of
# the bytes in a word. An image written by one is read by another, which is
# the strongest thing the format claims (runtime/image.c).
#
# The 64-bit PowerPC VM is big-endian and runs under qemu; its compiler is
# clang, which cross-compiles without a gcc for the target, with the linker
# and headers of the sysroot the distribution's binutils and libc provide.
PORTCC32   ?= $(CC)
# -msse2 -mfpmath=sse for the same reason the 32-bit Windows VM has them: the
# x87 stack holds a double with more bits than a double has, so arithmetic that
# stays in a register rounds differently from arithmetic on any other machine.
# Without them `Real.round` of a number just below a half gives 1 here and 0
# everywhere else.
PORTFLAGS32 ?= -m32 -msse2 -mfpmath=sse
PPCCC      ?= clang
PPCROOT    ?= /usr/powerpc64-linux-gnu
# -rpath as well as -L: the sysroot's libraries are not on the loader's path,
# and the VM must be loadable however it is started -- by the wrapper, which
# gives qemu -L, and by the kernel through binfmt_misc, which gives it nothing
# (that is what a fork by a second VM needs; tests/portability-skip.txt).
PPCFLAGS   ?= --target=powerpc64-linux-gnu -B$(PPCROOT)/bin -L$(PPCROOT)/lib -I$(PPCROOT)/include \
              -Wl,-dynamic-linker,$(PPCROOT)/lib/ld64.so.1 -Wl,-rpath,$(PPCROOT)/lib
QEMUPPC    ?= qemu-ppc64
# aarch64 (docs/plans/jit.md, M12): the second target of runtime/register's JIT,
# built with the same cross toolchain pattern (libc6-dev-arm64-cross,
# libgcc-13-dev-arm64-cross, binutils-aarch64-linux-gnu) and run by
# qemu-aarch64, with the JIT on
A64CC      ?= clang
A64ROOT    ?= /usr/aarch64-linux-gnu
A64FLAGS   ?= --target=aarch64-linux-gnu -B$(A64ROOT)/bin -L$(A64ROOT)/lib -I$(A64ROOT)/include \
              -Wl,-dynamic-linker,$(A64ROOT)/lib/ld-linux-aarch64.so.1 -Wl,-rpath,$(A64ROOT)/lib
# The VMs make dist ships. The portability binaries keep the sysroot
# interpreter, which a fork under binfmt opens by that path; a machine of
# that architecture opens /lib/ld-linux-aarch64.so.1 and /lib64/ld64.so.1.
DIST_A64FLAGS ?= --target=aarch64-linux-gnu -B$(A64ROOT)/bin -L$(A64ROOT)/lib -I$(A64ROOT)/include \
              -Wl,-dynamic-linker,/lib/ld-linux-aarch64.so.1
DIST_PPCFLAGS ?= --target=powerpc64-linux-gnu -B$(PPCROOT)/bin -L$(PPCROOT)/lib -I$(PPCROOT)/include \
              -Wl,-dynamic-linker,/lib64/ld64.so.1
QEMUA64    ?= qemu-aarch64
NEW_SRCS_A64 := runtime/main.c $(COPIES_SRCS) runtime/register/interp.c runtime/register/debug_loop.c runtime/register/slice_loop.c runtime/register/many_loop.c runtime/register/isa_regs.c runtime/register/live.c $(JIT_SRCS_A64) $(filter-out runtime/stack/isa_stack.c,$(RT_SRCS)) runtime/sys/sys_$(SYS).c
PORT_TIMEOUT ?= 900
GMP_LINUX32_PREFIX ?= $(GMP_CROSS_PREFIX)/linux32
GMP_PPC64_PREFIX ?= $(GMP_CROSS_PREFIX)/ppc64
# The clang/PPC optimized GMP build fails the retained division probe.
GMP_PPC64_FLAGS ?= --disable-assembly
GMP_AARCH64_PREFIX ?= $(GMP_CROSS_PREFIX)/aarch64

.PHONY: gmp-dep-portability
gmp-dep-portability: bin/rune-build
	bin/rune-build build-gmp --prefix '$(GMP_LINUX32_PREFIX)' --cc '$(PORTCC32)' --cflags='-O2 $(PORTFLAGS32)' --host i686-pc-linux-gnu --abi 32 --enable-fat --with-pic --jobs $(JOBS)
	bin/rune-build build-gmp --prefix '$(GMP_PPC64_PREFIX)' --cc '$(PPCCC)' --cflags='-O2 $(PPCFLAGS)' --host powerpc64-linux-gnu --runner '$(QEMUPPC) -L $(PPCROOT)' $(GMP_PPC64_FLAGS) --with-pic --jobs $(JOBS)
	bin/rune-build build-gmp --prefix '$(GMP_AARCH64_PREFIX)' --cc '$(A64CC)' --cflags='-O2 $(A64FLAGS)' --host aarch64-linux-gnu --runner '$(QEMUA64) -L $(A64ROOT)' --with-pic --jobs $(JOBS)

portability: bin/runevm-stack32 bin/runevm-stack-ppc64 bin/runevm32 bin/runevm-ppc64 bin/runevm-aarch64 build/register/divconst_test-aarch64

bin/runevm-stack32: $(VM_SRCS) $(VM_HDRS) Makefile | build/.doctor-portability
	@mkdir -p bin
	$(PORTCC32) $(CFLAGS) $(PORTFLAGS32) $(RT_INC) -o $@ $(VM_SRCS) -lm -pthread

# As with the host builds of the compiler, the name is a wrapper and the
# payload sits beside it: every runner takes --vm bin/runevm-stack-ppc64 and needs
# to know nothing of qemu.
bin/runevm-stack-ppc64.bin: $(VM_SRCS) $(VM_HDRS) Makefile | build/.doctor-portability
	@mkdir -p bin
	$(PPCCC) $(CFLAGS) $(PPCFLAGS) $(RT_INC) -o $@ $(VM_SRCS) -lm -pthread

bin/runevm-stack-ppc64: bin/runevm-stack-ppc64.bin Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec %s "$$d/runevm-stack-ppc64.bin" "$$@"\n' '$(QEMUPPC) -L $(PPCROOT)' > $@
	chmod +x $@

# runtime/register for the same two machines, from the sources bin/runevm-asan is
# built from (its instruction set's part in place of the stack bytecode's)
bin/runevm32: build/foreign-selected $(NEW_SRCS_X64) $(VM_HDRS) $(NEW_HDRS) Makefile $(GMP_CROSS_TOOL) gmp-force | build/.doctor-portability
	bin/rune-build build-gmp-vm --mode '$(GMP)' --prefix '$(GMP_LINUX32_PREFIX)' --cc '$(PORTCC32)' \
	  --cflags='$(CFLAGS) $(PORTFLAGS32)' --runner '' --config build/gmp/linux32 --out $@ \
	  --sources $(NEW_SRCS_X64) --headers $(VM_HDRS) $(NEW_HDRS) Makefile

bin/runevm-ppc64.bin: build/foreign-selected $(NEW_SRCS_X64) $(VM_HDRS) $(NEW_HDRS) Makefile $(GMP_CROSS_TOOL) gmp-force | build/.doctor-portability
	bin/rune-build build-gmp-vm --mode '$(GMP)' --prefix '$(GMP_PPC64_PREFIX)' --cc '$(PPCCC)' \
	  --cflags='$(CFLAGS) $(PPCFLAGS)' --runner '$(QEMUPPC) -L $(PPCROOT)' --config build/gmp/ppc64 --out $@ \
	  --sources $(NEW_SRCS_X64) --headers $(VM_HDRS) $(NEW_HDRS) Makefile

bin/runevm-ppc64: bin/runevm-ppc64.bin Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec %s "$$d/runevm-ppc64.bin" "$$@"\n' '$(QEMUPPC) -L $(PPCROOT)' > $@
	chmod +x $@

# the register VM for aarch64, its JIT included (M12): the encoder a64.c
# and the portable assembler's aarch64 side in place of x64.c's
bin/runevm-aarch64.bin: $(NEW_SRCS_A64) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) runtime/register/jit/a64.h runtime/register/jit/asm.h Makefile $(GMP_CROSS_TOOL) gmp-force | build/.doctor-portability
	bin/rune-build build-gmp-vm --mode '$(GMP)' --prefix '$(GMP_AARCH64_PREFIX)' --cc '$(A64CC)' \
	  --cflags='$(CFLAGS) $(A64FLAGS) -DRUNE_JIT=1' --runner '$(QEMUA64) -L $(A64ROOT)' --config build/gmp/aarch64 --out $@ \
	  --sources $(NEW_SRCS_A64) --headers $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) runtime/register/jit/a64.h runtime/register/jit/asm.h Makefile

bin/runevm-aarch64: bin/runevm-aarch64.bin Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec %s "$$d/runevm-aarch64.bin" "$$@"\n' '$(QEMUA64) -L $(A64ROOT)' > $@
	chmod +x $@

# What a native executable for AArch64 is linked with (rune
# --native=aarch64-linux -o PROG; ir-and-optimization M21), as
# build/librunevm.a and build/native-link.txt are for x86-64, in
# build/aarch64-linux: on such a machine by its own compiler, elsewhere with
# the cross toolchain and the GMP of bin/runevm-aarch64 (and as it, without
# libffi). Its calls of the shared libraries go through lib/link's stubs, not
# the global offset table (no -fno-plt), and it asks libgcc for nothing
# (-mno-outline-atomics; runtime/native/start.c has __clear_cache).
A64EXE := build/aarch64-linux
A64EXE_FLAGS := -fPIC -fvisibility=hidden -ftls-model=local-exec -mno-outline-atomics
A64EXE_SRCS := runtime/native/start.c $(filter-out runtime/copies.c,$(NEW_SRCS_A64))
A64EXE_OBJS := $(patsubst runtime/%.c,$(A64EXE)/librunevm/%.o,$(A64EXE_SRCS))
ifeq ($(HOST_AARCH64),yes)
A64EXE_CC = $(CC)
A64EXE_GMP := $(GMP_DIR)
A64EXE_DEFS = -DRUNE_JIT=$(RUNE_JIT) $(FFI_FLAGS)
A64EXE_LIBS = $(VM_LIBS)
A64EXE_NEEDS := $(GMP_DIR)/config.mk build/gmp/selected build/foreign-selected | build/.doctor-vm
else
A64EXE_CC = $(A64CC) -Qunused-arguments $(A64FLAGS)
A64EXE_GMP := build/gmp/aarch64
A64EXE_DEFS = -DRUNE_JIT=1
A64EXE_LIBS = -lm
A64EXE_NEEDS := | bin/runevm-aarch64.bin
endif
# (GMP's configuration is made with the VM: read when a recipe runs)
a64exe-gmp = $$(sed -n 's/^GMP_$(1) := //p' $(A64EXE_GMP)/config.mk)
$(A64EXE)/librunevm/main.o: A64EXE_FLAGS += -DRUNE_EMBEDDED=1
$(A64EXE)/librunevm/main.o $(A64EXE)/librunevm/prims.o: runtime/version.h
$(A64EXE)/librunevm/%.o: runtime/%.c $(RT_HDRS) $(NEW_HDRS) $(JIT_HDRS) runtime/register/jit/a64.h Makefile $(A64EXE_NEEDS)
	@mkdir -p $(dir $@)
	$(A64EXE_CC) $(CFLAGS) $(A64EXE_FLAGS) $(A64EXE_DEFS) $(RT_INC) $(call a64exe-gmp,CPPFLAGS) -include $(A64EXE_GMP)/config.h -c -o $@ $<
$(A64EXE)/librunevm.a: $(A64EXE_OBJS) scripts/native-link.sh
	$(call librunevm-a,$(A64EXE_CC),$(call a64exe-gmp,LDLIBS) $(A64EXE_LIBS))
$(A64EXE)/native-link.txt: $(A64EXE)/librunevm.a scripts/native-link.sh
	$(call native-link-txt,$(A64EXE_CC),$(call a64exe-gmp,LDLIBS) $(A64EXE_LIBS))
.PHONY: native-runtime-aarch64
native-runtime-aarch64: $(A64EXE)/librunevm.a $(A64EXE)/native-link.txt

# Explicit FFI acceptance VMs have independent configurations. They always use
# the pinned target library; ordinary portability and FFI=no builds stay usable
# without provisioning it. CrossVM hashes both archive and ownership receipt.
FFI_LINUX32_PREFIX ?= build/deps/libffi/linux32/install
FFI_AARCH64_PREFIX ?= build/deps/libffi/aarch64/install
FFI_PPC64_PREFIX ?= build/deps/libffi/ppc64/install
.PHONY: ffi-portability
ffi-portability: bin/runevm-ffi32 bin/runevm-stack-ffi32 bin/runevm-ffi-aarch64.bin bin/runevm-stack-ffi-aarch64.bin bin/runevm-ffi-ppc64.bin bin/runevm-stack-ffi-ppc64.bin

define ffi-cross-vm
bin/runevm$(1)-ffi$(2)$(3): $$(if $$(filter -stack,$(1)),$$(VM_SRCS),$(4)) $$(VM_HDRS) $$(NEW_HDRS) $$(JIT_HDRS) Makefile bin/rune-build gmp-force
	bin/rune-build build-ffi libffi --target $(5) --prefix '$$($(6))' --verify-only
	bin/rune-build build-gmp-vm --mode no --cc '$$($(7))' \
	  --cflags='$$(CFLAGS) $$($(8)) $(9) -DRUNE_FFI=1 -I$$($(6))/include' \
	  --runner '$(10)' --config build/ffi-vm/$(5)$(1) --out $$@ --ldlibs='-ldl -lm' \
	  --sources $$(if $$(filter -stack,$(1)),$$(VM_SRCS),$(4)) \
	  --objects $$($(6))/lib/libffi.a --headers $$(VM_HDRS) $$(NEW_HDRS) $$(JIT_HDRS) Makefile $$($(6))/rune-ffi-dependency.json
endef
$(eval $(call ffi-cross-vm,,32,,$(NEW_SRCS_X64),linux32,FFI_LINUX32_PREFIX,PORTCC32,PORTFLAGS32,,))
$(eval $(call ffi-cross-vm,,-aarch64,.bin,$(NEW_SRCS_A64),aarch64,FFI_AARCH64_PREFIX,A64CC,A64FLAGS,-DRUNE_JIT=1,$(QEMUA64) -L $(A64ROOT)))
$(eval $(call ffi-cross-vm,,-ppc64,.bin,$(NEW_SRCS_X64),ppc64,FFI_PPC64_PREFIX,PPCCC,PPCFLAGS,,$(QEMUPPC) -L $(PPCROOT)))
$(eval $(call ffi-cross-vm,-stack,32,,$(NEW_SRCS),linux32,FFI_LINUX32_PREFIX,PORTCC32,PORTFLAGS32,,))
$(eval $(call ffi-cross-vm,-stack,-aarch64,.bin,$(NEW_SRCS_A64),aarch64,FFI_AARCH64_PREFIX,A64CC,A64FLAGS,,$(QEMUA64) -L $(A64ROOT)))
$(eval $(call ffi-cross-vm,-stack,-ppc64,.bin,$(NEW_SRCS),ppc64,FFI_PPC64_PREFIX,PPCCC,PPCFLAGS,,$(QEMUPPC) -L $(PPCROOT)))

# The VMs make dist ships. The portability and Windows builds follow
# GMP=auto, which uses the SML fallback when the pinned library is absent
# and, on this machine, links bin/runevm to the shared libgmp.so. An
# archive has to run without that library, so these targets require the
# static GMP (--mode yes) and keep their own config directories.
# --with-pic on the packages: the VMs are PIE, and a non-PIC archive can
# need text relocations (docs/building.md).
GMP_DIST_NATIVE_PREFIX ?= $(GMP_CROSS_PREFIX)/native-dist
.PHONY: gmp-dep-dist-native
gmp-dep-dist-native: bin/rune-build
	bin/rune-build build-gmp --prefix '$(GMP_DIST_NATIVE_PREFIX)' \
	  $(if $(filter x86_64 i686 i386,$(shell uname -m)),--enable-fat) \
	  --with-pic --jobs $(JOBS)

bin/dist/runevm: $(NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) Makefile $(GMP_CROSS_TOOL) gmp-force gmp-dep-dist-native | build/.doctor-vm
	@mkdir -p bin/dist
	bin/rune-build build-gmp-vm --mode yes --prefix '$(GMP_DIST_NATIVE_PREFIX)' --cc '$(CC)' \
	  --cflags='$(CFLAGS) $(FFI_FLAGS) -DRUNE_JIT=$(RUNE_JIT)' --ldlibs='$(VM_LIBS)' \
	  --config build/gmp/native-dist --out $@ \
	  --sources $(NEW_SRCS) --headers $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) Makefile

bin/dist/runevm32: $(NEW_SRCS_X64) $(VM_HDRS) $(NEW_HDRS) Makefile $(GMP_CROSS_TOOL) gmp-force gmp-dep-portability | build/.doctor-portability
	@mkdir -p bin/dist
	bin/rune-build build-gmp-vm --mode yes --prefix '$(GMP_LINUX32_PREFIX)' --cc '$(PORTCC32)' \
	  --cflags='$(CFLAGS) $(PORTFLAGS32)' --runner '' --config build/gmp/linux32-dist --out $@ \
	  --sources $(NEW_SRCS_X64) --headers $(VM_HDRS) $(NEW_HDRS) Makefile

bin/dist/runevm.exe: $(WIN_NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) Makefile $(GMP_CROSS_TOOL) build/runevm-x64.o gmp-force gmp-dep-windows | build/.doctor-windows
	@mkdir -p bin/dist
	bin/rune-build build-gmp-vm --mode yes --prefix '$(GMP_WIN64_PREFIX)' --cc '$(WINCC)' \
	  --cflags='$(WINCFLAGS) $(FFI_WIN64_FLAGS)' --ldlibs='$(WIN_LIBS) $(FFI_WIN64_LIBS)' --config build/gmp/windows64-dist --out $@ --windows \
	  --objects build/runevm-x64.o \
	  --sources $(WIN_NEW_SRCS) --headers $(VM_HDRS) $(NEW_HDRS) Makefile

bin/dist/runevm32.exe: $(WIN_NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) Makefile $(GMP_CROSS_TOOL) build/runevm-x86.o gmp-force gmp-dep-windows | build/.doctor-windows
	@mkdir -p bin/dist
	bin/rune-build build-gmp-vm --mode yes --prefix '$(GMP_WIN32_PREFIX)' --cc '$(WINCC32)' \
	  --cflags='$(WINCFLAGS) $(WINCFLAGS32) $(FFI_WIN32_FLAGS)' --ldlibs='$(WIN_LIBS) $(FFI_WIN32_LIBS)' --config build/gmp/windows32-dist --out $@ --windows \
	  --objects build/runevm-x86.o \
	  --sources $(WIN_NEW_SRCS) --headers $(VM_HDRS) $(NEW_HDRS) Makefile

bin/dist/runevm-aarch64: $(NEW_SRCS_A64) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) runtime/register/jit/a64.h runtime/register/jit/asm.h Makefile $(GMP_CROSS_TOOL) gmp-force gmp-dep-portability | build/.doctor-portability
	@mkdir -p bin/dist
	bin/rune-build build-gmp-vm --mode yes --prefix '$(GMP_AARCH64_PREFIX)' --cc '$(A64CC)' \
	  --cflags='$(CFLAGS) $(DIST_A64FLAGS) -DRUNE_JIT=1' --runner '$(QEMUA64) -L $(A64ROOT)' --config build/gmp/aarch64-dist --out $@ \
	  --sources $(NEW_SRCS_A64) --headers $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) runtime/register/jit/a64.h runtime/register/jit/asm.h Makefile

bin/dist/runevm-ppc64: $(NEW_SRCS_X64) $(VM_HDRS) $(NEW_HDRS) Makefile $(GMP_CROSS_TOOL) gmp-force gmp-dep-portability | build/.doctor-portability
	@mkdir -p bin/dist
	bin/rune-build build-gmp-vm --mode yes --prefix '$(GMP_PPC64_PREFIX)' --cc '$(PPCCC)' \
	  --cflags='$(CFLAGS) $(DIST_PPCFLAGS)' --runner '$(QEMUPPC) -L $(PPCROOT)' --config build/gmp/ppc64-dist --out $@ \
	  --sources $(NEW_SRCS_X64) --headers $(VM_HDRS) $(NEW_HDRS) Makefile

# What an installed release makes native executables with (rune --native;
# docs/native.md; docs/building.md, Distribution): the runtimes above for the
# three targets, each in build/dist/TARGET with the GMP of the VM make dist
# ships for that machine linked in, since an executable, like the VM, has to
# run where there is no libgmp. Only GMP's arithmetic is compiled again.
DIST_EXE := build/dist
DIST_NATIVE := x86_64-linux x86_64-windows aarch64-linux
# (what the VM's build found of GMP: read when a recipe runs)
dist-gmp = $$(sed -n 's/^GMP_$(2) := //p' build/gmp/$(1)-dist/config.mk)
$(DIST_EXE)/x86_64-linux/intinf.o: runtime/intinf.c $(RT_HDRS) bin/dist/runevm
	@mkdir -p $(@D)
	$(CC) $(CFLAGS) $(EXE_FLAGS) -DRUNE_JIT=$(RUNE_JIT) $(RT_INC) $(call dist-gmp,native,CPPFLAGS) -include build/gmp/native-dist/config.h $(FFI_FLAGS) -c -o $@ $<
$(DIST_EXE)/x86_64-linux/librunevm.a: $(filter-out %/intinf.o,$(EXE_OBJS)) $(DIST_EXE)/x86_64-linux/intinf.o scripts/native-link.sh
	$(call librunevm-a,$(CC),$(call dist-gmp,native,LDLIBS) $(VM_LIBS))
$(DIST_EXE)/x86_64-linux/native-link.txt: $(DIST_EXE)/x86_64-linux/librunevm.a scripts/native-link.sh
	$(call native-link-txt,$(CC),$(call dist-gmp,native,LDLIBS) $(VM_LIBS))
$(DIST_EXE)/x86_64-windows/intinf.o: runtime/intinf.c $(RT_HDRS) bin/dist/runevm.exe
	@mkdir -p $(@D)
	$(WINCC) $(WINCFLAGS) -DRUNE_JIT=1 $(RT_INC) $(call dist-gmp,windows64,CPPFLAGS) -include build/gmp/windows64-dist/config.h $(FFI_WIN64_FLAGS) -c -o $@ $<
$(DIST_EXE)/x86_64-windows/native-link.txt: $(filter-out %/intinf.o,$(WIN_EXE_OBJS)) $(DIST_EXE)/x86_64-windows/intinf.o $(FFI_WIN64_LIBS) scripts/native-link-windows.sh
	$(call native-link-windows-txt,$(call dist-gmp,windows64,LDLIBS))
$(DIST_EXE)/x86_64-windows/librunevm.a: $(DIST_EXE)/x86_64-windows/native-link.txt ;
$(DIST_EXE)/aarch64-linux/intinf.o: runtime/intinf.c $(RT_HDRS) bin/dist/runevm-aarch64
	@mkdir -p $(@D)
	$(A64EXE_CC) $(CFLAGS) $(A64EXE_FLAGS) $(A64EXE_DEFS) $(RT_INC) $(call dist-gmp,aarch64,CPPFLAGS) -include build/gmp/aarch64-dist/config.h -c -o $@ $<
$(DIST_EXE)/aarch64-linux/librunevm.a: $(filter-out %/intinf.o,$(A64EXE_OBJS)) $(DIST_EXE)/aarch64-linux/intinf.o scripts/native-link.sh
	$(call librunevm-a,$(A64EXE_CC),$(call dist-gmp,aarch64,LDLIBS) $(A64EXE_LIBS))
$(DIST_EXE)/aarch64-linux/native-link.txt: $(DIST_EXE)/aarch64-linux/librunevm.a scripts/native-link.sh
	$(call native-link-txt,$(A64EXE_CC),$(call dist-gmp,aarch64,LDLIBS) $(A64EXE_LIBS))
.PHONY: native-runtime-dist
native-runtime-dist: $(foreach t,$(DIST_NATIVE),$(DIST_EXE)/$(t)/librunevm.a $(DIST_EXE)/$(t)/native-link.txt)

# The PowerPC VM runs under an emulator and is about ten times slower, so the
# Basis suite gets longer than the two minutes a program is otherwise given:
# the largest of the monomorphic tests takes 34 s here and about six minutes
# there.
test-portability: portability $(RUNE) vm bin/rune-windows bin/rune-matrix bin/rune-test
	$(RUNE_TEST) --tier test-portability

# ---------------------------------------------------------------- tests
# Depending on $(RUNE) builds whichever compiler the override names. The
# programs of tests/lang and tests/errors run on bin/rune-test, in the ways
# of the targets below (tests/runner/lang.sml), each target's by its tag:
# make test is test-steps, the rest of what it ran, and the runner's tier
# test. RUNE_TEST is the runner as these targets run it. RUNEVM goes into
# its environment only when it is overridden, as make would put it there:
# the scripts of the steps it runs read a RUNEVM, from other directories.
RUNE_TEST = GC_STRESS=$(GC_STRESS) $(if $(filter command line environment,$(origin RUNEVM)),RUNEVM=$(RUNEVM)) \
            NATIVE_HOST=$(NATIVE_HOST) MAKE='$(CHECK_MAKE)' \
            bin/rune-test run $(if $(filter command line environment,$(origin JOBS)),-j $(JOBS))
LOW_LEVEL_BINS := build/heap_test build/cells_test build/heap_test-gcbits build/heap_test-cards \
                  build/register/x64_test build/register/x64_fail_test build/register/a64_test build/register/a64_fail_test build/register/masm_test build/register/divconst_test
# The scheduler's queues and its idle protocol, with no VM (docs/runtime.md, The scheduler's
# queues): the test holds runtime/scheduler.c itself, with its places
LOW_LEVEL_BINS += build/scheduler_test
SCHEDULER_TEST := tests/runtime/scheduler_test.c runtime/sys/threads_$(SYS).c runtime/sys/sys_$(SYS).c
SCHEDULER_IN := $(SCHEDULER_TEST) runtime/scheduler.c runtime/scheduler.h runtime/sys/sys.h Makefile
build/scheduler_test: $(SCHEDULER_IN)
	@mkdir -p build
	$(CC) $(CFLAGS) $(RT_INC) -o $@ $(SCHEDULER_TEST) $(VM_LIBS)
build/scheduler_test-tsan: $(SCHEDULER_IN) | build/.doctor-tsan
	@mkdir -p build
	$(TSAN_CC) $(TSAN_CFLAGS) $(RT_INC) -o $@ $(SCHEDULER_TEST) $(VM_LIBS)
build/scheduler_test-32: $(SCHEDULER_IN) | build/.doctor-portability
	@mkdir -p build
	$(PORTCC32) $(CFLAGS) $(PORTFLAGS32) $(RT_INC) -o $@ $(SCHEDULER_TEST) -lm -pthread
SCHEDULER_TEST_WIN := tests/runtime/scheduler_test.c runtime/topology.c runtime/sys/sysfs.c runtime/sys/threads_win.c runtime/sys/sys_win.c
build/scheduler_test.exe: $(SCHEDULER_TEST_WIN) runtime/scheduler.c runtime/scheduler.h runtime/sys/sys.h Makefile | build/.doctor-windows
	@mkdir -p build
	$(WINCC) $(WINCFLAGS) $(RT_INC) -o $@ $(SCHEDULER_TEST_WIN) -static $(WIN_LIBS)
# (the runtime without a VM's loop and its main, for the C tests of it)
RT_TEST_SRCS := $(RT_SRCS) $(IO_SRCS) runtime/sys/threads_$(SYS).c runtime/sys/sys_$(SYS).c
build/heap_test: tests/runtime/heap_test.c $(RT_TEST_SRCS) $(VM_HDRS) runtime/census/census.h Makefile
	@mkdir -p build
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tests/runtime/heap_test.c $(RT_TEST_SRCS) $(VM_LIBS)
# a field that threads share (runtime/value.h), on the runtime as built
build/cells_test: tests/runtime/cells_test.c $(RT_TEST_SRCS) $(VM_HDRS) runtime/census/census.h Makefile
	@mkdir -p build
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tests/runtime/cells_test.c $(RT_TEST_SRCS) $(VM_LIBS)
build/heap_test-gcbits: tests/runtime/heap_test.c $(RT_TEST_SRCS) $(VM_HDRS) runtime/census/census.h Makefile
	@mkdir -p build
	$(CC) $(CFLAGS) -DRUNE_GC_BITS $(RT_INC) -o $@ tests/runtime/heap_test.c $(RT_TEST_SRCS) $(VM_LIBS)
build/heap_test-cards: tests/runtime/heap_test.c $(RT_TEST_SRCS) $(VM_HDRS) runtime/census/census.h Makefile
	@mkdir -p build
	$(CC) $(CFLAGS) -DRUNE_BARRIER_CARDS $(RT_INC) -o $@ tests/runtime/heap_test.c $(RT_TEST_SRCS) $(VM_LIBS)
# The stop of several workers (runtime/world.h), and the minor collection that
# they do together (runtime/gc/collectors.h), on the runtime as built but for
# its places, where the test holds a worker (RUNE_PLACES)
LOW_LEVEL_BINS += build/stop_test build/collectors_test
build/stop_test build/collectors_test: build/%: tests/runtime/%.c $(RT_TEST_SRCS) $(VM_HDRS) runtime/census/census.h Makefile
	@mkdir -p build
	$(CC) $(CFLAGS) -DRUNE_PLACES $(RT_INC) -o $@ tests/runtime/$*.c $(RT_TEST_SRCS) $(VM_LIBS)
# The C tests of operations that wait and of the heap of timers
# (docs/runtime.md, Operations that wait): on the runtime's files they stand
# on, IO_TEST_RT, with no VM; with a ring of 4 entries and 2 buffers that
# knows no more than the oldest kernel it is used on; under the address
# sanitizer and, in vm-tsan, the thread sanitizer, both with the test's own
# backend beside the system's (IO_LATE_RT); as in a build without threads, on
# io_none.c and threads_none.c; for Windows; and for the machines of make
# portability.
LOW_LEVEL_BINS += build/timer_test build/io_test build/io_test-small build/io_test-alone
build/timer_test: tests/runtime/timer_test.c runtime/timer.c runtime/timer.h Makefile
	@mkdir -p build
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tests/runtime/timer_test.c runtime/timer.c
build/io_test: tests/runtime/io_test.c $(IO_TEST_RT) $(RT_HDRS) Makefile
	@mkdir -p build
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tests/runtime/io_test.c $(IO_TEST_RT) $(VM_LIBS)
build/io_test-small: tests/runtime/io_test.c $(IO_TEST_RT) $(RT_HDRS) Makefile
	@mkdir -p build
	$(CC) $(CFLAGS) -DURING_ENTRIES=4 -DURING_BUFFERS=2 -DURING_FLOOR $(RT_INC) -o $@ tests/runtime/io_test.c $(IO_TEST_RT) $(VM_LIBS)
build/io_test-asan: tests/runtime/io_test.c tests/runtime/io_late.c $(IO_TEST_RT) $(RT_HDRS) Makefile | build/.doctor-asan
	@mkdir -p build
	$(CC) $(ASAN_CFLAGS) $(RT_INC) -o $@ tests/runtime/io_test.c $(IO_LATE_RT) $(VM_LIBS)
IO_TEST_ALONE := runtime/io.c runtime/timer.c runtime/sys/io_none.c runtime/sys/threads_none.c runtime/sys/sys_$(SYS).c
build/io_test-alone: tests/runtime/io_test.c $(IO_TEST_ALONE) $(RT_HDRS) Makefile
	@mkdir -p build
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tests/runtime/io_test.c $(IO_TEST_ALONE) $(VM_LIBS)
IO_TEST_WIN := tests/runtime/io_test.c $(WIN_IO_SRCS) runtime/topology.c runtime/sys/sysfs.c runtime/sys/threads_win.c runtime/sys/sys_win.c
build/io_test.exe: $(IO_TEST_WIN) $(RT_HDRS) Makefile | build/.doctor-windows
	@mkdir -p build
	$(WINCC) $(WINCFLAGS) $(RT_INC) -o $@ $(IO_TEST_WIN) -static $(WIN_LIBS)
build/io_test32.exe: $(IO_TEST_WIN) $(RT_HDRS) Makefile | build/.doctor-windows
	@mkdir -p build
	$(WINCC32) $(WINCFLAGS) $(WINCFLAGS32) $(RT_INC) -o $@ $(IO_TEST_WIN) -static $(WIN_LIBS)
IO_TEST_PORT := tests/runtime/io_test.c $(IO_TEST_RT)
build/io_test-32: $(IO_TEST_PORT) $(RT_HDRS) Makefile | build/.doctor-portability
	@mkdir -p build
	$(PORTCC32) $(CFLAGS) $(PORTFLAGS32) $(RT_INC) -o $@ $(IO_TEST_PORT) -lm -pthread
build/io_test-ppc64.bin: $(IO_TEST_PORT) $(RT_HDRS) Makefile | build/.doctor-portability
	@mkdir -p build
	$(PPCCC) $(CFLAGS) $(PPCFLAGS) $(RT_INC) -o $@ $(IO_TEST_PORT) -lm -pthread
build/io_test-aarch64.bin: $(IO_TEST_PORT) $(RT_HDRS) Makefile | build/.doctor-portability
	@mkdir -p build
	$(A64CC) $(CFLAGS) $(A64FLAGS) $(RT_INC) -o $@ $(IO_TEST_PORT) -lm -pthread
build/io_test-ppc64: build/io_test-ppc64.bin Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec %s "$$d/io_test-ppc64.bin" "$$@"\n' '$(QEMUPPC) -L $(PPCROOT)' > $@
	chmod +x $@
build/io_test-aarch64: build/io_test-aarch64.bin Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec %s "$$d/io_test-aarch64.bin" "$$@"\n' '$(QEMUA64) -L $(A64ROOT)' > $@
	chmod +x $@
test-steps: $(RUNE) vm bin/rune-windows bin/rune-test build/heap_test build/cells_test | build/.doctor-check
	$(RUNE_TEST) --tier test-low-level
test: $(RUNE) vm bin/rune-windows bin/rune-test build/heap_test build/cells_test | build/.doctor-check
	$(RUNE_TEST) --tier test

# The collector and its hooks (docs/plans/heap-layout.md, M7;
# docs/plans/garbage-collector-v2.md, M2 and M3). The C
# test of them (tests/runtime/heap_test.c) on the runtime as built and as
# built with each switch: four bits of the header set by the collector on
# every object it copies (RUNE_GC_BITS), and the barrier as a card mark
# (RUNE_BARRIER_CARDS). Then tests/lang on the VM of the first, as it comes
# and with every function compiled and a collection at every GC_STRESS-th
# allocation, as make test-stress has it (101 by default; GC_STRESS=1 at
# every one, which takes a quarter of an hour), so
# that a reader of a header's word that does not mask the bits fails, and on the VM
# of the second; and on bin/runevm with the heap checked before and after
# every collection of a heap of 64 KiB and a nursery of 8 KiB (--gc-verify),
# the barrier's cards with it. The C tests are in make check (the level
# milestone); the runs of tests/lang in the tag check (the level campaign),
# a part of them in make check too.
test-heap-steps: bin/rune-test build/heap_test build/heap_test-gcbits build/heap_test-cards | build/.doctor-check
	$(RUNE_TEST) --tier test-heap-hooks
test-heap: build/heap_test build/heap_test-gcbits build/heap_test-cards bin/runevm-gcbits bin/runevm-cards bin/runevm-escape bin/runevm-stack-escape $(RUNE) vm bin/rune-test
	$(RUNE_TEST) --tier test-heap

# The two collectors (docs/runtime.md, *The garbage collector*;
# docs/plans/garbage-collector-v2.md, D3): tests/lang under each, on both
# VMs, with the heap checked before and after every collection of a heap of
# 64 KiB and a nursery of 8 KiB, and the low-pause one with every function
# compiled and a collection at every GC_STRESS-th allocation (make
# test-stress runs the default, throughput); and each with the old space
# compacted at every full collection (--gc-compact, D4). In the tag check
# (the level campaign), a part of it in make check.
test-gc: $(RUNE) vm bin/rune-test | build/.doctor-check
	$(RUNE_TEST) --tier test-gc

# tests/lang with bin/rune and with each of the six host builds, and the
# bytecode of every program, the compiler and runedoc from all
# seven builds compared (cross/*). They need the six hosts (make hosts
# HOSTS=all): the host builds' tests are of the hosts' suites (make
# check-hosts; cross/* is HOSTS=cross), never part of make check.
test-all: host-builds vm bin/rune-test | build/.doctor-check
	$(RUNE_TEST) --tier test-all

check-cross: host-builds bin/rune-boot bin/runedoc-boot bin/rune.stack.rbc bin/runedoc.stack.rbc bin/runevm-stack bin/rune-test | build/.doctor-check
	$(RUNE_TEST) --tier check-cross

# Every instruction says where it came from, and the line is one the file has.
# The intermediate representations (docs/ir.md): the dumps of tests/ir, and
# every program of tests/lang and tests/perf the same at -O0 and -O2, whole
# and in units, on both bytecodes and at tier 2 of the JIT, with the lint of
# every pass on, which makes the register bytecode's same bytes as with it off
# (docs/plans/middle-end.md, M2; docs/plans/correctness/linting.md, M1).
test-ir: $(RUNE) vm bin/rune-test
	$(RUNE_TEST) --tier test-ir

check-levels: $(RUNE) vm basis-cache bin/rune-test
	$(RUNE_TEST) --tier check-levels

# Every program of tests/lang and tests/perf compiled a unit per file (--units)
# prints, traces and exits as the program compiled whole, at -O0 to -O2, on
# both bytecodes; the programs of several files of tests/units do what they
# expect; and the compiler compiled in units compiles itself to bin/rune.rbc
# (docs/units.md; docs/plans/incremental-compilation.md, M2).
check-units: $(RUNE) bin/rune-boot bin/runevm bin/runevm-stack bin/rune-test bin/rune-scenarios bin/rune-functor-gen
	$(RUNE_TEST) --tier check-units
check-units-steps: $(RUNE) bin/rune-boot bin/runevm bin/runevm-stack bin/rune-test
	$(RUNE_TEST) --tier check-units-bootstrap

# rune-repl (docs/repl.md): the compiler and the REPL, compiled a unit per
# file into bin/rune-repl.units (their units in order, and the sources they
# came from), and loaded unit by unit by bin/rune-repl.load.rbc, so that the
# REPL and what it compiles share one Basis Library (incremental roadmap, M4);
# sourced from rune-repl.build / rune-repl.plan
REPL_SRCS := build/config.sml $(SOURCES_REPL) src/main/repl-main.sml
bin/rune-repl.units/units: bin/rune-boot rune-repl.build $(REPL_SRCS) $(wildcard lib/basis/*.sml lib/basis/library.build)
	rm -rf bin/rune-repl.units
	bin/rune-boot --allow-prim --units --basis all --emit-units bin/rune-repl.units -o bin/rune-repl.rbc $(REPL_SRCS)
bin/rune-repl.load.rbc: bin/rune-boot src/repl/load.sml lib/basis/library.build
	bin/rune-boot -o $@ src/repl/load.sml
# the REPL started once and saved once it has compiled its library again
# (docs/repl.md): what bin/rune-repl restores, its arguments the files to
# use; it reads the Basis's documentation for :doc before it is saved
bin/rune-repl.img: bin/rune-repl.units/units bin/rune-repl.load.rbc bin/runevm docs/lib/basis/members.json
	bin/runevm --heap-size 67108864 bin/rune-repl.load.rbc bin/rune-repl.units/units --make-image $@ < /dev/null
bin/rune-repl: bin/rune-repl.img
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ "$$1" = --dap ]; then shift; exec "$$d/rune-dap" "$$@"; fi\nexec "$$d/runevm" --heap-size 67108864 --restore "$$d/rune-repl.img" -- "$$@"\n' > $@
	chmod +x $@
# the same for Windows' command prompt, beside runevm.exe (M6)
bin/rune-repl.cmd: Makefile
	printf '@echo off\r\n"%%~dp0runevm.exe" --heap-size 67108864 --restore "%%~dp0rune-repl.img" -- %%*\r\n' > $@
repl: bin/rune-repl bin/rune-repl.cmd

# The REPL's transcripts, on every mode of the JIT (docs/repl.md)
test-repl: bin/rune-repl bin/runevm bin/rune-test
	$(RUNE_TEST) --tier test-repl

# rune-kernel, a Jupyter kernel for Standard ML (docs/kernel.md): a bridge
# in SML over lib/jupyter that drives the REPL's engine as its child
bin/rune-kernel.rbc: $(RUNE) src/front/engine.sml src/dap/translate.sml lib/compiler/util/ident.sml src/kernel/kernel.sml FORCE \
                     $(wildcard lib/jupyter/*.sml lib/zmtp/*.sml lib/net/*.sml lib/net/addr/*.sml lib/binary/*.sml lib/checksum/*.sml lib/digest/*.sml lib/json/*.sml lib/jsonrpc/*.sml lib/unicode/*.sml lib/collections/*.sml lib/io/*.sml)
	$(RUNE) --allow-prim --library jupyter --library jsonrpc --library binary --library checksum --library digest --library unicode --library json --library net --library net/addr --library collections --library io src/front/engine.sml src/dap/translate.sml \
	  lib/compiler/util/ident.sml src/kernel/kernel.sml -o $@
bin/rune-kernel: bin/rune-kernel.rbc bin/rune-repl.img bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" "$$d/rune-kernel.rbc" --vm "$$d/runevm" --image "$$d/rune-repl.img" --program "$$d/rune-kernel.rbc" "$$@"\n' > $@
	chmod +x $@
kernel: bin/rune-kernel
# and again with the engine's channel a connection, as on Windows
# (src/front/engine.sml)
test-kernel: bin/rune-kernel bin/rune-test bin/rune-protocol-check
	$(RUNE_TEST) --tier test-kernel

# rune-dap, the Debug Adapter Protocol for Standard ML (docs/dap.md): an
# adapter in SML over lib/dap that drives the REPL's engine as its child;
# `rune-repl --dap` is it
bin/rune-dap.rbc: $(RUNE) src/front/engine.sml src/dap/translate.sml src/dap/adapter.sml FORCE $(wildcard lib/collections/*.sml lib/dap/*.sml lib/json/*.sml lib/jsonrpc/*.sml lib/binary/*.sml lib/digest/*.sml)
	$(RUNE) --allow-prim --library collections --library dap --library jsonrpc --library json --library binary --library digest src/front/engine.sml src/dap/translate.sml src/dap/adapter.sml -o $@
bin/rune-dap: bin/rune-dap.rbc bin/rune-repl.img bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" "$$d/rune-dap.rbc" --vm "$$d/runevm" --image "$$d/rune-repl.img" "$$@"\n' > $@
	chmod +x $@
dap: bin/rune-dap
test-dap: bin/rune-dap bin/rune-repl bin/rune-test bin/rune-protocol-check
	$(RUNE_TEST) --tier test-dap

# The REPL's engine and its protocol (docs/repl-protocol.md): each script
# of tests/repl-protocol played to rune-repl --engine, as a front drives it
test-repl-protocol: bin/rune-repl bin/runevm bin/rune-test bin/rune-protocol-check
	$(RUNE_TEST) --tier test-repl-protocol

# Programs on a terminal (docs/plans/repl.md, M1): each script of
# tests/terminal starts a program through the runtime PTY and checks its
# terminal model; its capability probe exercises that PTY boundary.
test-terminal: bin/rune-repl bin/runevm $(RUNE) bin/rune-terminal bin/rune-test
	$(RUNE_TEST) --tier test-terminal

# diagnostics rendered with colour, and the palette's contrast (docs/diagnostics.md)
test-diagnostics: $(RUNE) bin/rune-test
	$(RUNE_TEST) --tier test-diagnostics

# the cache's scenarios (tests/incremental/SCENARIOS.md; docs/units.md, The cache)
test-deps: $(RUNE) vm bin/rune-test bin/rune-scenarios
	$(RUNE_TEST) --tier test-deps

test-dynamic: $(RUNE) vm bin/rune-test bin/rune-scenarios
	$(RUNE_TEST) --tier test-dynamic

# build files (docs/build.md)
test-build: $(RUNE) vm bin/rune-test bin/rune-scenarios bin/rune-migrate
	$(RUNE_TEST) --tier test-build

# make install staged and checked (bin/rune-scenarios install): the bytecode
# compiler's, and that of a host build of each kind, a program and a heap,
# where the host is installed (the hosts' suites; the runner makes their
# builds)
test-install: all repl dap kernel rscheme rlisp bin/rune-scenarios bin/rune-test
	RUNE_HEAP=$(RUNE_HEAP) SMLNJ=$(SMLNJ) $(RUNE_TEST) --tier test-install

# the distribution archives, with stand-in binaries (bin/rune-scenarios dist),
# and one with the compiler and its frozen layer, installed and compiling
test-dist: $(RUNE) vm basis-cache bin/rhc bin/rprolog bin/rscheme bin/rlisp bin/rune-scenarios bin/rune-windows bin/rune-test
	$(RUNE_TEST) --tier test-dist

# the compiler as a service, a prototype (src/driver/serve.sml)
test-serve: $(RUNE) vm basis-cache bin/rune-test
	$(RUNE_TEST) --tier test-serve

# the compiler the same bytes every way it is built (docs/units.md, Parallel builds)
check-reproducible: $(RUNE) vm basis-cache bin/rune.rbc bin/rune-test
	$(RUNE_TEST) --tier check-reproducible

test-incremental: $(RUNE) vm basis-cache bin/rune-repl bin/rune-test bin/rune-incremental bin/rune-external
	$(RUNE_TEST) --tier test-incremental

# a compile's static layer is an analysis's (docs/units.md, Layers); RUNE_LAYER_TREES names builds outside the tree
test-layers: $(RUNE) vm basis-cache bin/rune-test bin/rune-incremental
	$(RUNE_TEST) --tier test-layers

# the random edits at length (docs/testing.md, The checks of the cache); a
# milestone that changes a key runs it. RUNE_CACHE_SEED=N draws other edits
test-cache-random: $(RUNE) vm basis-cache bin/rune-test bin/rune-incremental
	$(RUNE_TEST) --tier test-cache-random

check-positions: $(RUNE) $(RUNEVM) bin/rune-test
	$(RUNE_TEST) --tier check-positions

check-docs: check-docs-generated bin/rune-test bin/rune-doc-check
	$(RUNE_TEST) --tier docs-consistency

check-docs-generated: $(RUNE) $(RUNEDOC) FORCE
	$(RUNE_STACK) --basis-check
	$(RUNEDOC) --lint lib/basis/*.sml lib/random/*.sml lib/rational/*.sml lib/bdd/*.sml lib/simplex/*.sml lib/fd/*.sml lib/test/property/*.sml lib/test/property/basis/*.sml lib/test/property/basis/*/*.sml lib/test/unit/*.sml lib/test/runner/*.sml lib/language/c/*.sml lib/language/cpp/*.sml lib/language/haskell/*.sml lib/language/prolog/*/*.sml lib/language/scheme/*/*.sml lib/language/lisp/*/*.sml lib/ffi/model/*.sml lib/ffi/marshal/*.sml lib/ffi/runtime/*.sml lib/sdl/*.sml lib/ffi/win32/common/*.sml lib/ffi/win32/native/*.sml lib/ffi/win32/sdldriver/*.sml lib/ffi/win32/model/*.sml lib/ffi/win32/mock/*.sml lib/net/*.sml lib/net/addr/*.sml lib/net/sim/*.sml lib/rdf/http/*.sml lib/rdf/sqlite/*.sml lib/midi/net/*.sml lib/json/path/*.sml lib/asn1/xer/*.sml lib/asn1/jer/*.sml lib/markdown/frontmatter/*.sml lib/odf/package/*.sml lib/svg/draw/*.sml lib/pdf/draw/*.sml lib/pdf/xmp/*.sml lib/mathml/draw/*.sml lib/mathml/eval/*.sml $(wildcard $(foreach l,$(REPL_LIBS),lib/$(l)/*.sml)) lib/compiler/*.sml lib/compiler/*/*.sml lib/native/backend/*.sml src/*/*.sml && echo "lint-docs: OK (the comments of the libraries and of src are in the language of doc comments)"
	$(RUNEDOC) $(DOCS_BASIS) --check
	$(RUNEDOC) $(DOCS_RANDOM) --check
	$(RUNEDOC) $(DOCS_RATIONAL) --check
	$(RUNEDOC) $(DOCS_BDD) --check
	$(RUNEDOC) $(DOCS_SIMPLEX) --check
	$(RUNEDOC) $(DOCS_FD) --check
	$(RUNEDOC) $(DOCS_PROPERTY) --check
	$(RUNEDOC) $(DOCS_PROPERTY_BASIS) --check
	$(RUNEDOC) $(DOCS_UNIT) --check
	$(RUNEDOC) $(DOCS_RUNNER) --check
	$(RUNEDOC) $(DOCS_C) --check
	$(RUNEDOC) $(DOCS_CPP) --check
	$(RUNEDOC) $(DOCS_HASKELL) --check
	$(RUNEDOC) $(DOCS_PROLOG) --check
	$(RUNEDOC) $(DOCS_SCHEME) --check
	$(RUNEDOC) $(DOCS_LISP) --check
	$(RUNEDOC) $(DOCS_FFI_MODEL) --check
	$(RUNEDOC) $(DOCS_FFI_MARSHAL) --check
	$(RUNEDOC) $(DOCS_FFI_RUNTIME) --check
	$(RUNEDOC) $(DOCS_WIN32_COMMON) --check
	$(RUNEDOC) $(DOCS_WIN32_MODEL) --check
	$(RUNEDOC) $(DOCS_WIN32_MOCK) --check
	$(RUNEDOC) $(DOCS_SDL) --check
	$(RUNEDOC) $(DOCS_WIN32_SDL_DRIVER) --check
	$(RUNEDOC) $(DOCS_WIN32_NATIVE) --check
	$(RUNEDOC) $(DOCS_NET_ADDR) --check
	$(RUNEDOC) $(DOCS_NET) --check
	$(RUNEDOC) $(DOCS_NET_SIM) --check
	$(RUNEDOC) $(DOCS_RDF_HTTP) --check
	$(RUNEDOC) $(DOCS_RDF_SQLITE) --check
	$(RUNEDOC) $(DOCS_MIDI_NET) --check
	$(RUNEDOC) $(DOCS_JSON_PATH) --check
	$(RUNEDOC) $(DOCS_BINFMT_OBJ) --check
	$(RUNEDOC) $(DOCS_ASN1_XER) --check
	$(RUNEDOC) $(DOCS_ASN1_JER) --check
	$(RUNEDOC) $(DOCS_MARKDOWN_FRONTMATTER) --check
	$(RUNEDOC) $(DOCS_PRETTY_REPL) --check
	$(RUNEDOC) $(DOCS_ODF_PACKAGE) --check
	$(RUNEDOC) $(DOCS_SVG_DRAW) --check
	$(RUNEDOC) $(DOCS_PDF_DRAW) --check
	$(RUNEDOC) $(DOCS_PDF_XMP) --check
	$(RUNEDOC) $(DOCS_CALENDAR_PLOT) $(if $(wildcard docs/lib/calendar-plot/artifacts.tsv),--artifacts-dir docs/lib/calendar-plot,) --check
	$(RUNEDOC) $(DOCS_MATHML_DRAW) --check
	$(RUNEDOC) $(DOCS_MATHML_EVAL) --check
	$(RUNEDOC) $(DOCS_MATH_ALGEBRA) --check
	$(RUNEDOC) $(DOCS_MATH_DATA) --check
	$(RUNEDOC) $(DOCS_MATH_NT) --check
	$(RUNEDOC) $(DOCS_MATH_FLOAT) --check
	$(RUNEDOC) $(DOCS_MATH_REALINF) --check
	$(RUNEDOC) $(DOCS_MATH_POLY) --check
	$(RUNEDOC) $(DOCS_MATH_PADIC) --check
	$(RUNEDOC) $(DOCS_MATH_LINALG) --check
	$(RUNEDOC) $(DOCS_MATH_GROUP) --check
	$(RUNEDOC) $(DOCS_MATH_NF) --check
	$(RUNEDOC) $(DOCS_MATH_NCALG) --check
	$(RUNEDOC) $(DOCS_MATH_REP) --check
	$(RUNEDOC) $(DOCS_MATH_LIE) --check
	$(RUNEDOC) $(DOCS_MATH_COMMALG) --check
	$(RUNEDOC) $(DOCS_MATH_FUNFIELD) --check
	$(RUNEDOC) $(DOCS_MATH_TOPOLOGY) --check
	$(RUNEDOC) $(DOCS_MATH_POLYTOPE) --check
	$(RUNEDOC) $(DOCS_MATH_SCHEME) --check
	$(RUNEDOC) $(DOCS_MATH_CSA) --check
	$(RUNEDOC) $(DOCS_MATH_CURVE) --check
	$(RUNEDOC) $(DOCS_MATH_MODFORM) --check
	$(RUNEDOC) $(DOCS_MATH_LFUN) --check
	$(RUNEDOC) $(DOCS_MATH_COMB) --check
	$(RUNEDOC) $(DOCS_MATH_CODE) --check
	$(RUNEDOC) $(DOCS_MATH_INTERP) --check
	$(RUNEDOC) $(DOCS_MATH_DIFFEQ) --check
	$(RUNEDOC) $(DOCS_MATH_PDE) --check
	$(RUNEDOC) $(DOCS_MATH_OPT) --check
	$(RUNEDOC) $(DOCS_MATH_OPT_IO) --check
	$(RUNEDOC) $(DOCS_MATH_CPSAT) --check
	$(RUNEDOC) $(DOCS_MATH_CPSAT_IO) --check
	$(RUNEDOC) $(DOCS_MATH_ROUTING) --check
	$(RUNEDOC) $(DOCS_MATH_ROUTING_IO) --check
	$(RUNEDOC) $(DOCS_MATH_COMBOPT) --check
	$(RUNEDOC) $(DOCS_MATH_COMBOPT_IO) --check
	$(RUNEDOC) $(DOCS_COMPAT_PARI) --check
	$(RUNEDOC) $(DOCS_COMPAT_PARI_PLOT) --check
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_GROUP) --check
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_ALG) --check
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_REP) --check
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_LIE) --check
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_COMMALG) --check
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_FIELDS) --check
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_GEOM) --check
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_ARITH) --check
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_DISCRETE) --check
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA) --check
	$(RUNEDOC) $(DOCS_COMPAT_NAG_BASE) --check
	$(RUNEDOC) $(DOCS_COMPAT_NAG_CORE) --check
	$(RUNEDOC) $(DOCS_COMPAT_NAG_LINALG) --check
	$(RUNEDOC) $(DOCS_COMPAT_NAG_SPARSEFFT) --check
	$(RUNEDOC) $(DOCS_COMPAT_NAG_INTERP) --check
	$(RUNEDOC) $(DOCS_COMPAT_NAG_DIFFEQ) --check
	$(RUNEDOC) $(DOCS_COMPAT_NAG_PDE) --check
	$(RUNEDOC) $(DOCS_COMPAT_NAG_OPT) --check
	$(RUNEDOC) $(DOCS_COMPAT_NAG_STATS) --check
	$(RUNEDOC) $(DOCS_COMPAT_NAG_FINANCE) --check
	$(RUNEDOC) $(DOCS_COMPAT_NAG) --check
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_BASE) --check
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_LP) --check
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_SAT) --check
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_FLATZINC) --check
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_MATHOPT) --check
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_ROUTING) --check
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_COMBOPT) --check
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS) --check
	$(RUNEDOC) $(DOCS_LOGIC_REWRITE) --check
	$(RUNEDOC) $(DOCS_LOGIC_SAT) --check
	$(RUNEDOC) $(DOCS_GRAPH_EXACT) --check
	$(RUNEDOC) $(DOCS_GRAPH_SPARSE) --check
	$(RUNEDOC) $(DOCS_DOT_GRAPH) --check
	$(RUNEDOC) $(DOCS_DOT_VIZ) --check
	$(RUNEDOC) $(DOCS_GRAPHIO_VIZ) --check
	$(RUNEDOC) $(DOCS_TENSOR_IO) --check
	$(RUNEDOC) $(DOCS_TENSOR_IMAGE) --check
	$(RUNEDOC) $(DOCS_TENSOR_AUDIO) --check
	$(RUNEDOC) $(DOCS_TENSOR_RELATION) --check
	$(RUNEDOC) $(DOCS_TENSOR_REALINF) --check
	$(RUNEDOC) $(DOCS_SPARSE_EXACT) --check
	$(RUNEDOC) $(DOCS_SPARSE_IO) --check
	$(RUNEDOC) $(DOCS_SPARSE_PLOT) --check
	$(RUNEDOC) $(DOCS_FFT_AUTOGRAD) --check
	$(RUNEDOC) $(DOCS_FFT_PLOT) --check
	$(RUNEDOC) $(DOCS_NN_ONNX) --check
	$(RUNEDOC) $(DOCS_NN_LLM) --check
	$(RUNEDOC) $(DOCS_NN_WHISPER) --check
	$(RUNEDOC) $(DOCS_ASTRO_IO) --check
	$(RUNEDOC) $(DOCS_ASTRO_EPHEM) --check
	$(RUNEDOC) $(DOCS_ASTRO_HEALPIX) --check
	$(RUNEDOC) $(DOCS_ASTRO_PLOT) --check
	$(RUNEDOC) $(DOCS_ASTRO_RELATION) --check
	$(RUNEDOC) $(DOCS_BIO_IO) --check
	$(RUNEDOC) $(DOCS_BIO_PLOT) --check
	$(RUNEDOC) $(DOCS_BIO_GRAPH) --check
	$(RUNEDOC) $(DOCS_BIO_RELATION) --check
	$(RUNEDOC) $(DOCS_CHEM_IO) --check
	$(RUNEDOC) $(DOCS_CHEM_DRAW) --check
	$(RUNEDOC) $(DOCS_GIS_IO) --check
	$(RUNEDOC) $(DOCS_GIS_SQLITE) --check
	$(RUNEDOC) $(DOCS_GIS_RASTER) --check
	$(RUNEDOC) $(DOCS_GIS_VIZ) $(if $(wildcard docs/lib/gis-viz/artifacts.tsv),--artifacts-dir docs/lib/gis-viz,) --check
	$(RUNEDOC) $(DOCS_GIS_GEOIP) --check
	$(RUNEDOC) $(DOCS_GIS_NETWORK) --check
	$(RUNEDOC) $(DOCS_GIS_NETWORK_IO) --check
	$(RUNEDOC) $(DOCS_ML_IO) --check
	$(RUNEDOC) $(DOCS_ML_RELATION) --check
	$(RUNEDOC) $(DOCS_ML_PLOT) --check
	$(RUNEDOC) $(DOCS_STATS_CORE) --check
	$(RUNEDOC) $(DOCS_STATS_MULTIVAR) --check
	$(RUNEDOC) $(DOCS_STATS_RELATION) --check
	$(RUNEDOC) $(DOCS_STATS_IO) --check
	$(RUNEDOC) $(DOCS_STATS_PLOT) --check
	$(RUNEDOC) $(DOCS_NLP_TOKENIZERS) --check
	$(RUNEDOC) $(DOCS_NLP_MORPH) --check
	$(RUNEDOC) $(DOCS_NLP_SPEECH) --check
	$(RUNEDOC) $(DOCS_NLP_DRAW) $(if $(wildcard docs/lib/nlp-draw/artifacts.tsv),--artifacts-dir docs/lib/nlp-draw,) --check
	$(RUNEDOC) $(DOCS_NLP_RELATION) --check
	$(RUNEDOC) $(DOCS_MESH_CSG) --check
	$(RUNEDOC) $(DOCS_MESH_GEOM) --check
	$(RUNEDOC) $(DOCS_MESH_IO) --check
	$(RUNEDOC) $(DOCS_MESH_DRAW) $(if $(wildcard docs/lib/mesh-draw/artifacts.tsv),--artifacts-dir docs/lib/mesh-draw,) --check
	$(RUNEDOC) $(DOCS_UNITS_TENSOR) --check
	$(RUNEDOC) $(DOCS_UNITS_REALINF) --check
	$(RUNEDOC) $(DOCS_UNITS_RELATION) --check
	$(RUNEDOC) $(DOCS_UNITS_PLOT) --check
	$(foreach l,$(CONCURRENT_LIBS),$(RUNEDOC) $(call docs_concurrent,$(l)) --check &&) true
	$(foreach l,$(DOC_LIBS),$(RUNEDOC) $(call docs_lib,$(l)) $(if $(and $(filter $(l),$(ARTIFACT_LIBS)),$(wildcard docs/lib/$(l)/artifacts.tsv)),--artifacts-dir docs/lib/$(l),) --check &&) true
	$(RUNEDOC) $(DOCS_OVERVIEW) --check
	$(RUNEDOC) --palette docs/lib/palette --check

# The generated documentation (docs/plans/docgen.md): `make docs` writes it,
# and it is committed; check-docs fails when it is not what the sources give.
# tests/basis/annotations.txt is what the suite knows about other implementations,
# made from deviations.txt by bin/rune-generate annotations and committed.
DOCS_BASIS := --lib lib --library basis --tests tests/basis --annotations tests/basis/annotations.txt \
              --law-skips tests/basis/law-skips.txt \
              --out docs/lib/basis \
              --conventions ../conventions.md --emit-conventions
# the libraries beside it (docs/plans/quickcheck.md, D1)
DOCS_RANDOM := --lib lib --library random --out docs/lib/random --basis-docs ../basis \
               --conventions ../conventions.md
DOCS_PROPERTY := --lib lib --library test/property --out docs/lib/test/property --basis-docs ../../basis \
                 --library-docs random ../../random --conventions ../../conventions.md
# the arbitraries of the Basis Library's types, the library beside it (in a
# directory of its own: runedoc removes from its output what it did not write)
DOCS_PROPERTY_BASIS := --lib lib --library test/property/basis --out docs/lib/test/property-basis \
                       --basis-docs ../../basis --library-docs random ../../random --library-docs test/property ../property \
                       --conventions ../../conventions.md
# the unit-testing library (docs/plans/unit-testing.md, M1)
DOCS_UNIT := --lib lib --library test/unit --out docs/lib/test/unit --basis-docs ../../basis \
             --library-docs collections ../../collections --library-docs test/property ../property \
             --conventions ../../conventions.md
# the runner (docs/plans/unit-testing.md, M3)
DOCS_RUNNER := --lib lib --library test/runner --out docs/lib/test/runner --basis-docs ../../basis \
               --library-docs collections ../../collections --library-docs io ../../io --library-docs json ../../json --library-docs test/unit ../unit --library-docs terminal ../../terminal \
               --conventions ../../conventions.md
# the networking libraries (docs/plans/lib/net.md): the addresses, which
# every SML system builds, the sockets and the simulated network, each in a
# directory of its own beside the others (runedoc removes from its output
# what it did not write)
DOCS_NET_ADDR := --lib lib --library net/addr --out docs/lib/net-addr --basis-docs ../basis \
                 --conventions ../conventions.md
DOCS_NET := --lib lib --library net --out docs/lib/net --basis-docs ../basis \
            --library-docs net/addr ../net-addr --library-docs collections ../collections --conventions ../conventions.md
DOCS_NET_SIM := --lib lib --library net/sim --out docs/lib/net-sim --basis-docs ../basis \
                --library-docs net/addr ../net-addr --library-docs net ../net --library-docs random ../random \
                --conventions ../conventions.md
DOCS_RDF_HTTP := --lib lib --library rdf/http --out docs/lib/rdf-http --basis-docs ../basis \
                 --library-docs unicode ../unicode --library-docs uri ../uri --library-docs json ../json --library-docs http ../http --library-docs rdf ../rdf \
                 --conventions ../conventions.md
DOCS_RDF_SQLITE := --lib lib --library rdf/sqlite --out docs/lib/rdf-sqlite --basis-docs ../basis \
                   --library-docs sqlite ../sqlite --library-docs rdf ../rdf \
                   --conventions ../conventions.md
DOCS_MIDI_NET := --lib lib --library midi/net --out docs/lib/midi-net --basis-docs ../basis \
                 --library-docs binary ../binary --library-docs net/addr ../net-addr --library-docs net ../net --library-docs midi ../midi \
                 --conventions ../conventions.md
DOCS_BINFMT_OBJ := --lib lib --library binfmt/obj --out docs/lib/binfmt-obj --basis-docs ../basis \
                   --library-docs binary ../binary --library-docs unicode ../unicode --library-docs digest ../digest --library-docs compress ../compress --library-docs pretty ../pretty --library-docs json ../json --library-docs binfmt ../binfmt \
                   --conventions ../conventions.md
DOCS_JSON_PATH := --lib lib --library json/path --out docs/lib/json-path --basis-docs ../basis \
                  --library-docs collections ../collections --library-docs unicode ../unicode --library-docs regex ../regex --library-docs json ../json \
                  --conventions ../conventions.md
DOCS_ASN1_XER := --lib lib --library asn1/xer --out docs/lib/asn1-xer --basis-docs ../basis \
                 --library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs xml ../xml --library-docs asn1 ../asn1 \
                 --conventions ../conventions.md
DOCS_ASN1_JER := --lib lib --library asn1/jer --out docs/lib/asn1-jer --basis-docs ../basis \
                 --library-docs binary ../binary --library-docs unicode ../unicode --library-docs json ../json --library-docs asn1 ../asn1 \
                 --conventions ../conventions.md
DOCS_MARKDOWN_FRONTMATTER := --lib lib --library markdown/frontmatter --out docs/lib/markdown-frontmatter --basis-docs ../basis \
                             --library-docs unicode ../unicode --library-docs json ../json --library-docs yaml ../yaml --library-docs toml ../toml --library-docs markdown ../markdown \
                             --conventions ../conventions.md
DOCS_ODF_PACKAGE := --lib lib --library odf/package --out docs/lib/odf-package --basis-docs ../basis \
                    --library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs digest ../digest --library-docs calendar ../calendar --library-docs compress ../compress --library-docs pretty ../pretty --library-docs xml ../xml --library-docs color ../color --library-docs io ../io --library-docs crypto ../crypto --library-docs zip ../zip --library-docs xmldsig ../xmldsig --library-docs rdf ../rdf \
                    --conventions ../conventions.md
DOCS_SVG_DRAW := --lib lib --library svg/draw --out docs/lib/svg-draw --basis-docs ../basis \
                 --library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs checksum ../checksum --library-docs color ../color --library-docs geom2d ../geom2d --library-docs css ../css --library-docs opentype ../opentype --library-docs image ../image --library-docs png ../png --library-docs font ../font --library-docs draw ../draw --library-docs svg ../svg \
                 --conventions ../conventions.md
DOCS_PDF_DRAW := --lib lib --library pdf/draw --out docs/lib/pdf-draw --basis-docs ../basis \
                 --library-docs collections ../collections --library-docs digest ../digest --library-docs compress ../compress --library-docs color ../color --library-docs geom2d ../geom2d --library-docs opentype ../opentype --library-docs image ../image --library-docs font ../font --library-docs draw ../draw --library-docs pdf ../pdf \
                 --conventions ../conventions.md
DOCS_PDF_XMP := --lib lib --library pdf/xmp --out docs/lib/pdf-xmp --basis-docs ../basis \
                --library-docs xml ../xml --library-docs rdf ../rdf --library-docs pdf ../pdf \
                --conventions ../conventions.md
DOCS_CALENDAR_PLOT := --lib lib --library calendar/plot --out docs/lib/calendar-plot --basis-docs ../basis \
                      --library-docs color ../color --library-docs viz ../viz --library-docs calendar ../calendar --library-docs plot ../plot \
                      --conventions ../conventions.md
DOCS_MATHML_DRAW := --lib lib --library mathml/draw --out docs/lib/mathml-draw --basis-docs ../basis \
                    --library-docs mathml ../mathml --library-docs unicode ../unicode --library-docs xml ../xml --library-docs css ../css --library-docs color ../color --library-docs geom2d ../geom2d --library-docs opentype ../opentype --library-docs image ../image --library-docs font ../font --library-docs draw ../draw --library-docs svg ../svg --library-docs svg/draw ../svg-draw \
                    --conventions ../conventions.md
DOCS_MATHML_EVAL := --lib lib --library mathml/eval --out docs/lib/mathml-eval --basis-docs ../basis \
                    --library-docs mathml ../mathml --library-docs unicode ../unicode --library-docs rational ../rational --library-docs math/float ../math/float --library-docs math/realinf ../math/realinf \
                    --conventions ../conventions.md
DOCS_MATH_ALGEBRA := --lib lib --library math/algebra --out docs/lib/math/algebra --basis-docs ../../basis \
                     --library-docs rational ../../rational --library-docs random ../../random --conventions ../../conventions.md
DOCS_MATH_DATA := --lib lib --library math/data --out docs/lib/math/data --basis-docs ../../basis \
                  --library-docs io ../../io --library-docs compress ../../compress --library-docs rational ../../rational --library-docs math/algebra ../algebra --conventions ../../conventions.md
DOCS_MATH_NT := --lib lib --library math/nt --out docs/lib/math/nt --basis-docs ../../basis \
                --library-docs rational ../../rational --library-docs random ../../random --library-docs math/algebra ../algebra --library-docs math/realinf ../realinf --conventions ../../conventions.md
DOCS_MATH_FLOAT := --lib lib --library math/float --out docs/lib/math/float --basis-docs ../../basis \
                   --library-docs collections ../../collections --library-docs random ../../random --library-docs math/algebra ../algebra --conventions ../../conventions.md
DOCS_MATH_REALINF := --lib lib --library math/realinf --out docs/lib/math/realinf --basis-docs ../../basis \
                     --library-docs rational ../../rational --library-docs collections ../../collections --library-docs math/algebra ../algebra --library-docs pretty ../../pretty --library-docs pretty/repl ../../pretty-repl --conventions ../../conventions.md
DOCS_MATH_POLY := --lib lib --library math/poly --out docs/lib/math/poly --basis-docs ../../basis \
                  --library-docs collections ../../collections --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/realinf ../realinf --conventions ../../conventions.md
DOCS_MATH_PADIC := --lib lib --library math/padic --out docs/lib/math/padic --basis-docs ../../basis --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/linalg ../linalg --library-docs math/realinf ../realinf --conventions ../../conventions.md
DOCS_MATH_LINALG := --lib lib --library math/linalg --out docs/lib/math/linalg --basis-docs ../../basis --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/realinf ../realinf --library-docs sparse/exact ../../sparse-exact --conventions ../../conventions.md
DOCS_MATH_GROUP := --lib lib --library math/group --out docs/lib/math/group --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/linalg ../linalg --library-docs sparse/exact ../../sparse-exact --conventions ../../conventions.md
DOCS_MATH_NF := --lib lib --library math/nf --out docs/lib/math/nf --basis-docs ../../basis --library-docs rational ../../rational --library-docs random ../../random --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/padic ../padic --library-docs math/linalg ../linalg --library-docs math/realinf ../realinf --library-docs math/group ../group --conventions ../../conventions.md
DOCS_MATH_NCALG := --lib lib --library math/ncalg --out docs/lib/math/ncalg --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/linalg ../linalg --library-docs sparse/exact ../../sparse-exact --conventions ../../conventions.md
DOCS_MATH_REP := --lib lib --library math/rep --out docs/lib/math/rep --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/padic ../padic --library-docs math/linalg ../linalg --library-docs sparse/exact ../../sparse-exact --library-docs math/group ../group --library-docs math/ncalg ../ncalg --conventions ../../conventions.md
DOCS_MATH_LIE := --lib lib --library math/lie --out docs/lib/math/lie --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/linalg ../linalg --library-docs math/group ../group --library-docs math/ncalg ../ncalg --library-docs math/rep ../rep --conventions ../../conventions.md
DOCS_MATH_COMMALG := --lib lib --library math/commalg --out docs/lib/math/commalg --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/linalg ../linalg --library-docs sparse/exact ../../sparse-exact --conventions ../../conventions.md
DOCS_MATH_FUNFIELD := --lib lib --library math/funfield --out docs/lib/math/funfield --basis-docs ../../basis --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/linalg ../linalg --conventions ../../conventions.md
DOCS_MATH_TOPOLOGY := --lib lib --library math/topology --out docs/lib/math/topology --basis-docs ../../basis --library-docs collections ../../collections --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/linalg ../linalg --library-docs sparse/exact ../../sparse-exact --conventions ../../conventions.md
DOCS_MATH_POLYTOPE := --lib lib --library math/polytope --out docs/lib/math/polytope --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs rational ../../rational --library-docs simplex ../../simplex --library-docs graph ../../graph --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/linalg ../linalg --conventions ../../conventions.md
DOCS_MATH_SCHEME := --lib lib --library math/scheme --out docs/lib/math/scheme --basis-docs ../../basis --library-docs collections ../../collections --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/realinf ../realinf --library-docs math/linalg ../linalg --library-docs math/commalg ../commalg --library-docs math/funfield ../funfield --library-docs math/polytope ../polytope --conventions ../../conventions.md
DOCS_MATH_CSA := --lib lib --library math/csa --out docs/lib/math/csa --basis-docs ../../basis --library-docs rational ../../rational --library-docs random ../../random --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/linalg ../linalg --library-docs math/ncalg ../ncalg --library-docs math/nf ../nf --library-docs math/funfield ../funfield --conventions ../../conventions.md
DOCS_MATH_CURVE := --lib lib --library math/curve --out docs/lib/math/curve --basis-docs ../../basis --library-docs rational ../../rational --library-docs random ../../random --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/padic ../padic --library-docs math/linalg ../linalg --library-docs math/realinf ../realinf --library-docs math/group ../group --library-docs math/commalg ../commalg --library-docs math/nf ../nf --library-docs math/funfield ../funfield --library-docs math/csa ../csa --conventions ../../conventions.md
DOCS_MATH_MODFORM := --lib lib --library math/modform --out docs/lib/math/modform --basis-docs ../../basis --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/padic ../padic --library-docs math/linalg ../linalg --library-docs math/realinf ../realinf --library-docs math/nf ../nf --library-docs math/csa ../csa --library-docs math/curve ../curve --conventions ../../conventions.md
DOCS_MATH_LFUN := --lib lib --library math/lfun --out docs/lib/math/lfun --basis-docs ../../basis --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/linalg ../linalg --library-docs math/realinf ../realinf --library-docs math/nf ../nf --library-docs math/curve ../curve --library-docs math/modform ../modform --conventions ../../conventions.md
DOCS_MATH_COMB := --lib lib --library math/comb --out docs/lib/math/comb --basis-docs ../../basis --library-docs collections ../../collections --library-docs rational ../../rational --library-docs graph ../../graph --library-docs graph/exact ../../graph-exact --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/linalg ../linalg --conventions ../../conventions.md
DOCS_MATH_CODE := --lib lib --library math/code --out docs/lib/math/code --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs rational ../../rational --library-docs digest ../../digest --library-docs graph ../../graph --library-docs math/algebra ../algebra --library-docs math/nt ../nt --library-docs math/poly ../poly --library-docs math/linalg ../linalg --library-docs sparse/exact ../../sparse-exact --library-docs math/funfield ../funfield --conventions ../../conventions.md
DOCS_MATH_INTERP := --lib lib --library math/interp --out docs/lib/math/interp --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs math/algebra ../algebra --library-docs math/float ../float --library-docs tensor ../../tensor --library-docs geom2d ../../geom2d --library-docs mesh ../../mesh --library-docs simplex ../../simplex --library-docs pretty ../../pretty --library-docs pretty/repl ../../pretty-repl --conventions ../../conventions.md
DOCS_MATH_DIFFEQ := --lib lib --library math/diffeq --out docs/lib/math/diffeq --basis-docs ../../basis --library-docs collections ../../collections --library-docs math/algebra ../algebra --library-docs math/float ../float --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs pretty ../../pretty --library-docs pretty/repl ../../pretty-repl --conventions ../../conventions.md
DOCS_MATH_PDE := --lib lib --library math/pde --out docs/lib/math/pde --basis-docs ../../basis --library-docs collections ../../collections --library-docs math/algebra ../algebra --library-docs math/float ../float --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs fft ../../fft --library-docs geom2d ../../geom2d --library-docs mesh ../../mesh --library-docs math/diffeq ../diffeq --library-docs pretty ../../pretty --library-docs pretty/repl ../../pretty-repl --conventions ../../conventions.md
DOCS_MATH_OPT := --lib lib --library math/opt --out docs/lib/math/opt --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs rational ../../rational --library-docs math/algebra ../algebra --library-docs math/float ../float --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs autograd ../../autograd --library-docs simplex ../../simplex --library-docs graph ../../graph --library-docs graph/exact ../../graph-exact --library-docs fd ../../fd --library-docs pretty ../../pretty --library-docs pretty/repl ../../pretty-repl --conventions ../../conventions.md
DOCS_MATH_OPT_IO := --lib lib --library math/opt/io --out docs/lib/math/opt-io --basis-docs ../../basis --library-docs binary ../../binary --library-docs collections ../../collections --library-docs io ../../io --library-docs compress ../../compress --library-docs protobuf ../../protobuf --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs math/opt ../opt --conventions ../../conventions.md
DOCS_MATH_CPSAT := --lib lib --library math/cpsat --out docs/lib/math/cpsat --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs rational ../../rational --library-docs logic/sat ../../logic-sat --library-docs fd ../../fd --library-docs graph ../../graph --library-docs math/opt ../opt --library-docs pretty ../../pretty --library-docs pretty/repl ../../pretty-repl --conventions ../../conventions.md
DOCS_MATH_CPSAT_IO := --lib lib --library math/cpsat/io --out docs/lib/math/cpsat-io --basis-docs ../../basis --library-docs binary ../../binary --library-docs collections ../../collections --library-docs io ../../io --library-docs compress ../../compress --library-docs protobuf ../../protobuf --library-docs fd ../../fd --library-docs math/cpsat ../cpsat --conventions ../../conventions.md
DOCS_MATH_ROUTING := --lib lib --library math/routing --out docs/lib/math/routing --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs fd ../../fd --library-docs graph ../../graph --library-docs graph/exact ../../graph-exact --library-docs math/opt ../opt --library-docs math/cpsat ../cpsat --library-docs pretty ../../pretty --library-docs pretty/repl ../../pretty-repl --conventions ../../conventions.md
DOCS_MATH_ROUTING_IO := --lib lib --library math/routing/io --out docs/lib/math/routing-io --basis-docs ../../basis --library-docs binary ../../binary --library-docs collections ../../collections --library-docs io ../../io --library-docs compress ../../compress --library-docs protobuf ../../protobuf --library-docs math/routing ../routing --conventions ../../conventions.md
DOCS_MATH_COMBOPT := --lib lib --library math/combopt --out docs/lib/math/combopt --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs rational ../../rational --library-docs fd ../../fd --library-docs graph ../../graph --library-docs graph/exact ../../graph-exact --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs math/opt ../opt --library-docs math/cpsat ../cpsat --library-docs pretty ../../pretty --library-docs pretty/repl ../../pretty-repl --conventions ../../conventions.md
DOCS_MATH_COMBOPT_IO := --lib lib --library math/combopt/io --out docs/lib/math/combopt-io --basis-docs ../../basis --library-docs binary ../../binary --library-docs collections ../../collections --library-docs io ../../io --library-docs compress ../../compress --library-docs protobuf ../../protobuf --library-docs math/combopt ../combopt --conventions ../../conventions.md
DOCS_COMPAT_PARI := --lib lib --library compat/pari --out docs/lib/compat/pari --basis-docs ../../basis --library-docs rational ../../rational --library-docs random ../../random --library-docs math/algebra ../../math/algebra --library-docs math/data ../../math/data --library-docs math/realinf ../../math/realinf --library-docs math/nt ../../math/nt --library-docs math/poly ../../math/poly --library-docs math/padic ../../math/padic --library-docs math/linalg ../../math/linalg --library-docs math/nf ../../math/nf --library-docs math/ncalg ../../math/ncalg --library-docs math/csa ../../math/csa --library-docs math/curve ../../math/curve --library-docs math/modform ../../math/modform --library-docs math/lfun ../../math/lfun --conventions ../../conventions.md
DOCS_COMPAT_PARI_PLOT := --lib lib --library compat/pari/plot --out docs/lib/compat/pari-plot --basis-docs ../../basis --library-docs collections ../../collections --library-docs color ../../color --library-docs geom2d ../../geom2d --library-docs opentype ../../opentype --library-docs font ../../font --library-docs draw ../../draw --library-docs plot ../../plot --library-docs svg ../../svg --library-docs svg/draw ../../svg-draw --library-docs png ../../png --library-docs pdf/draw ../../pdf-draw --library-docs math/algebra ../../math/algebra --library-docs math/realinf ../../math/realinf --library-docs compat/pari ../pari --conventions ../../conventions.md
DOCS_COMPAT_MAGMA_GROUP := --lib lib --library compat/magma/group --out docs/lib/compat/magma-group --basis-docs ../../basis --library-docs random ../../random --library-docs rational ../../rational --library-docs math/algebra ../../math/algebra --library-docs math/data ../../math/data --library-docs math/linalg ../../math/linalg --library-docs math/group ../../math/group --conventions ../../conventions.md
DOCS_COMPAT_MAGMA_ALG := --lib lib --library compat/magma/alg --out docs/lib/compat/magma-alg --basis-docs ../../basis --library-docs random ../../random --library-docs rational ../../rational --library-docs math/algebra ../../math/algebra --library-docs math/poly ../../math/poly --library-docs math/linalg ../../math/linalg --library-docs math/ncalg ../../math/ncalg --conventions ../../conventions.md
DOCS_COMPAT_MAGMA_REP := --lib lib --library compat/magma/rep --out docs/lib/compat/magma-rep --basis-docs ../../basis --library-docs random ../../random --library-docs rational ../../rational --library-docs math/algebra ../../math/algebra --library-docs math/poly ../../math/poly --library-docs math/padic ../../math/padic --library-docs math/linalg ../../math/linalg --library-docs math/ncalg ../../math/ncalg --library-docs math/rep ../../math/rep --conventions ../../conventions.md
DOCS_COMPAT_MAGMA_LIE := --lib lib --library compat/magma/lie --out docs/lib/compat/magma-lie --basis-docs ../../basis --library-docs random ../../random --library-docs rational ../../rational --library-docs math/algebra ../../math/algebra --library-docs math/poly ../../math/poly --library-docs math/linalg ../../math/linalg --library-docs math/group ../../math/group --library-docs math/rep ../../math/rep --library-docs math/lie ../../math/lie --conventions ../../conventions.md
DOCS_COMPAT_MAGMA_COMMALG := --lib lib --library compat/magma/commalg --out docs/lib/compat/magma-commalg --basis-docs ../../basis --library-docs random ../../random --library-docs rational ../../rational --library-docs math/algebra ../../math/algebra --library-docs math/poly ../../math/poly --library-docs math/linalg ../../math/linalg --library-docs math/commalg ../../math/commalg --conventions ../../conventions.md
DOCS_COMPAT_MAGMA_FIELDS := --lib lib --library compat/magma/fields --out docs/lib/compat/magma-fields --basis-docs ../../basis --library-docs rational ../../rational --library-docs math/algebra ../../math/algebra --library-docs math/nt ../../math/nt --library-docs math/poly ../../math/poly --library-docs math/padic ../../math/padic --library-docs math/linalg ../../math/linalg --library-docs math/realinf ../../math/realinf --library-docs math/group ../../math/group --library-docs math/nf ../../math/nf --library-docs math/funfield ../../math/funfield --conventions ../../conventions.md
DOCS_COMPAT_MAGMA_GEOM := --lib lib --library compat/magma/geom --out docs/lib/compat/magma-geom --basis-docs ../../basis --library-docs rational ../../rational --library-docs math/algebra ../../math/algebra --library-docs math/data ../../math/data --library-docs math/poly ../../math/poly --library-docs math/realinf ../../math/realinf --library-docs math/linalg ../../math/linalg --library-docs sparse/exact ../../sparse-exact --library-docs math/commalg ../../math/commalg --library-docs math/funfield ../../math/funfield --library-docs math/topology ../../math/topology --library-docs math/polytope ../../math/polytope --library-docs math/scheme ../../math/scheme --conventions ../../conventions.md
DOCS_COMPAT_MAGMA_ARITH := --lib lib --library compat/magma/arith --out docs/lib/compat/magma-arith --basis-docs ../../basis --library-docs rational ../../rational --library-docs math/algebra ../../math/algebra --library-docs math/nt ../../math/nt --library-docs math/poly ../../math/poly --library-docs math/padic ../../math/padic --library-docs math/linalg ../../math/linalg --library-docs math/realinf ../../math/realinf --library-docs math/group ../../math/group --library-docs math/nf ../../math/nf --library-docs math/funfield ../../math/funfield --library-docs math/csa ../../math/csa --library-docs math/curve ../../math/curve --library-docs math/modform ../../math/modform --library-docs math/lfun ../../math/lfun --conventions ../../conventions.md
DOCS_COMPAT_MAGMA_DISCRETE := --lib lib --library compat/magma/discrete --out docs/lib/compat/magma-discrete --basis-docs ../../basis --library-docs rational ../../rational --library-docs graph ../../graph --library-docs math/algebra ../../math/algebra --library-docs math/nt ../../math/nt --library-docs math/poly ../../math/poly --library-docs math/realinf ../../math/realinf --library-docs math/linalg ../../math/linalg --library-docs sparse/exact ../../sparse-exact --library-docs math/group ../../math/group --library-docs math/rep ../../math/rep --library-docs math/nf ../../math/nf --library-docs math/funfield ../../math/funfield --library-docs math/polytope ../../math/polytope --library-docs math/comb ../../math/comb --library-docs math/code ../../math/code --conventions ../../conventions.md
DOCS_COMPAT_MAGMA := --lib lib --library compat/magma --out docs/lib/compat/magma --basis-docs ../../basis --library-docs random ../../random --library-docs rational ../../rational --library-docs math/algebra ../../math/algebra --library-docs math/data ../../math/data --library-docs math/realinf ../../math/realinf --library-docs math/poly ../../math/poly --library-docs math/linalg ../../math/linalg --library-docs sparse/exact ../../sparse-exact --library-docs math/group ../../math/group --library-docs math/ncalg ../../math/ncalg --library-docs math/rep ../../math/rep --library-docs math/lie ../../math/lie --library-docs math/commalg ../../math/commalg --library-docs math/nf ../../math/nf --library-docs math/funfield ../../math/funfield --library-docs math/polytope ../../math/polytope --library-docs math/scheme ../../math/scheme --library-docs math/curve ../../math/curve --library-docs math/modform ../../math/modform --library-docs math/lfun ../../math/lfun --library-docs math/comb ../../math/comb --library-docs math/code ../../math/code --library-docs compat/magma/group ../magma-group --library-docs compat/magma/alg ../magma-alg --library-docs compat/magma/rep ../magma-rep --library-docs compat/magma/lie ../magma-lie --library-docs compat/magma/commalg ../magma-commalg --library-docs compat/magma/fields ../magma-fields --library-docs compat/magma/geom ../magma-geom --library-docs compat/magma/arith ../magma-arith --library-docs compat/magma/discrete ../magma-discrete --conventions ../../conventions.md
DOCS_COMPAT_NAG_BASE := --lib lib --library compat/nag/base --out docs/lib/compat/nag-base --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs math/algebra ../../math/algebra --library-docs math/float ../../math/float --library-docs calendar ../../calendar --conventions ../../conventions.md
DOCS_COMPAT_NAG_CORE := --lib lib --library compat/nag/core --out docs/lib/compat/nag-core --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs math/algebra ../../math/algebra --library-docs math/float ../../math/float --conventions ../../conventions.md
DOCS_COMPAT_NAG_LINALG := --lib lib --library compat/nag/linalg --out docs/lib/compat/nag-linalg --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs math/algebra ../../math/algebra --library-docs math/float ../../math/float --library-docs tensor ../../tensor --conventions ../../conventions.md
DOCS_COMPAT_NAG_SPARSEFFT := --lib lib --library compat/nag/sparsefft --out docs/lib/compat/nag-sparsefft --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs math/algebra ../../math/algebra --library-docs math/float ../../math/float --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs fft ../../fft --conventions ../../conventions.md
DOCS_COMPAT_NAG_INTERP := --lib lib --library compat/nag/interp --out docs/lib/compat/nag-interp --basis-docs ../../basis --library-docs collections ../../collections --library-docs math/algebra ../../math/algebra --library-docs math/float ../../math/float --library-docs tensor ../../tensor --library-docs math/interp ../../math/interp --conventions ../../conventions.md
DOCS_COMPAT_NAG_DIFFEQ := --lib lib --library compat/nag/diffeq --out docs/lib/compat/nag-diffeq --basis-docs ../../basis --library-docs collections ../../collections --library-docs math/algebra ../../math/algebra --library-docs math/float ../../math/float --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs math/diffeq ../../math/diffeq --conventions ../../conventions.md
DOCS_COMPAT_NAG_PDE := --lib lib --library compat/nag/pde --out docs/lib/compat/nag-pde --basis-docs ../../basis --library-docs collections ../../collections --library-docs math/algebra ../../math/algebra --library-docs math/float ../../math/float --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs geom2d ../../geom2d --library-docs mesh ../../mesh --library-docs math/diffeq ../../math/diffeq --library-docs math/pde ../../math/pde --conventions ../../conventions.md
DOCS_COMPAT_NAG_OPT := --lib lib --library compat/nag/opt --out docs/lib/compat/nag-opt --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs math/algebra ../../math/algebra --library-docs math/float ../../math/float --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs math/opt ../../math/opt --library-docs math/opt/io ../../math/opt-io --conventions ../../conventions.md
DOCS_COMPAT_NAG_STATS := --lib lib --library compat/nag/stats --out docs/lib/compat/nag-stats --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs math/algebra ../../math/algebra --library-docs math/float ../../math/float --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs fft ../../fft --library-docs stats/core ../../stats-core --library-docs stats/multivar ../../stats-multivar --library-docs stats ../../stats --conventions ../../conventions.md
DOCS_COMPAT_NAG_FINANCE := --lib lib --library compat/nag/finance --out docs/lib/compat/nag-finance --basis-docs ../../basis --library-docs collections ../../collections --library-docs math/algebra ../../math/algebra --library-docs math/float ../../math/float --library-docs tensor ../../tensor --library-docs finance ../../finance --conventions ../../conventions.md
DOCS_COMPAT_NAG := --lib lib --library compat/nag --out docs/lib/compat/nag --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs calendar ../../calendar --library-docs math/algebra ../../math/algebra --library-docs math/float ../../math/float --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs fft ../../fft --library-docs geom2d ../../geom2d --library-docs mesh ../../mesh --library-docs math/interp ../../math/interp --library-docs math/diffeq ../../math/diffeq --library-docs math/pde ../../math/pde --library-docs math/opt ../../math/opt --library-docs math/opt/io ../../math/opt-io --library-docs stats/core ../../stats-core --library-docs stats/multivar ../../stats-multivar --library-docs stats ../../stats --library-docs finance ../../finance --library-docs compat/nag/base ../nag-base --library-docs compat/nag/core ../nag-core --library-docs compat/nag/linalg ../nag-linalg --library-docs compat/nag/sparsefft ../nag-sparsefft --library-docs compat/nag/interp ../nag-interp --library-docs compat/nag/diffeq ../nag-diffeq --library-docs compat/nag/pde ../nag-pde --library-docs compat/nag/opt ../nag-opt --library-docs compat/nag/stats ../nag-stats --library-docs compat/nag/finance ../nag-finance --conventions ../../conventions.md
DOCS_COMPAT_ORTOOLS_BASE := --lib lib --library compat/ortools/base --out docs/lib/compat/ortools-base --basis-docs ../../basis --library-docs collections ../../collections --library-docs fd ../../fd --library-docs graph ../../graph --library-docs graph/exact ../../graph-exact --library-docs math/opt ../../math/opt --conventions ../../conventions.md
DOCS_COMPAT_ORTOOLS_LP := --lib lib --library compat/ortools/lp --out docs/lib/compat/ortools-lp --basis-docs ../../basis --library-docs collections ../../collections --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs math/opt ../../math/opt --library-docs math/opt/io ../../math/opt-io --conventions ../../conventions.md
DOCS_COMPAT_ORTOOLS_SAT := --lib lib --library compat/ortools/sat --out docs/lib/compat/ortools-sat --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs fd ../../fd --library-docs math/cpsat ../../math/cpsat --library-docs math/cpsat/io ../../math/cpsat-io --conventions ../../conventions.md
DOCS_COMPAT_ORTOOLS_FLATZINC := --lib lib --library compat/ortools/flatzinc --out docs/lib/compat/ortools-flatzinc --basis-docs ../../basis --library-docs collections ../../collections --library-docs math/cpsat ../../math/cpsat --library-docs math/cpsat/io ../../math/cpsat-io --conventions ../../conventions.md
DOCS_COMPAT_ORTOOLS_MATHOPT := --lib lib --library compat/ortools/mathopt --out docs/lib/compat/ortools-mathopt --basis-docs ../../basis --library-docs collections ../../collections --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs math/opt ../../math/opt --library-docs math/opt/io ../../math/opt-io --library-docs math/cpsat ../../math/cpsat --library-docs math/combopt ../../math/combopt --conventions ../../conventions.md
DOCS_COMPAT_ORTOOLS_ROUTING := --lib lib --library compat/ortools/routing --out docs/lib/compat/ortools-routing --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs math/routing ../../math/routing --library-docs math/routing/io ../../math/routing-io --conventions ../../conventions.md
DOCS_COMPAT_ORTOOLS_COMBOPT := --lib lib --library compat/ortools/combopt --out docs/lib/compat/ortools-combopt --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs math/opt ../../math/opt --library-docs math/cpsat ../../math/cpsat --library-docs math/combopt ../../math/combopt --library-docs math/combopt/io ../../math/combopt-io --conventions ../../conventions.md
DOCS_COMPAT_ORTOOLS := --lib lib --library compat/ortools --out docs/lib/compat/ortools --basis-docs ../../basis --library-docs collections ../../collections --library-docs random ../../random --library-docs fd ../../fd --library-docs graph ../../graph --library-docs graph/exact ../../graph-exact --library-docs tensor ../../tensor --library-docs sparse ../../sparse --library-docs math/opt ../../math/opt --library-docs math/opt/io ../../math/opt-io --library-docs math/cpsat ../../math/cpsat --library-docs math/cpsat/io ../../math/cpsat-io --library-docs math/routing ../../math/routing --library-docs math/routing/io ../../math/routing-io --library-docs math/combopt ../../math/combopt --library-docs math/combopt/io ../../math/combopt-io --library-docs compat/ortools/base ../ortools-base --library-docs compat/ortools/lp ../ortools-lp --library-docs compat/ortools/sat ../ortools-sat --library-docs compat/ortools/flatzinc ../ortools-flatzinc --library-docs compat/ortools/mathopt ../ortools-mathopt --library-docs compat/ortools/routing ../ortools-routing --library-docs compat/ortools/combopt ../ortools-combopt --conventions ../../conventions.md
DOCS_LOGIC_REWRITE := --lib lib --library logic/rewrite --out docs/lib/logic-rewrite --basis-docs ../basis \
                      --library-docs collections ../collections --library-docs digest ../digest \
                      --conventions ../conventions.md
DOCS_LOGIC_SAT := --lib lib --library logic/sat --out docs/lib/logic-sat --basis-docs ../basis \
                  --library-docs collections ../collections --library-docs random ../random \
                  --conventions ../conventions.md
DOCS_GRAPH_EXACT := --lib lib --library graph/exact --out docs/lib/graph-exact --basis-docs ../basis \
                    --library-docs collections ../collections --library-docs graph ../graph --library-docs simplex ../simplex --library-docs fd ../fd \
                    --conventions ../conventions.md
DOCS_GRAPH_SPARSE := --lib lib --library graph/sparse --out docs/lib/graph-sparse --basis-docs ../basis \
                     --library-docs collections ../collections --library-docs random ../random --library-docs graph ../graph --library-docs tensor ../tensor --library-docs sparse ../sparse \
                     --conventions ../conventions.md
DOCS_DOT_GRAPH := --lib lib --library dot/graph --out docs/lib/dot-graph --basis-docs ../basis \
                  --library-docs collections ../collections --library-docs dot ../dot --library-docs graph ../graph \
                  --conventions ../conventions.md
DOCS_DOT_VIZ := --lib lib --library dot/viz --out docs/lib/dot-viz --basis-docs ../basis \
                --library-docs collections ../collections --library-docs dot ../dot --library-docs dot/graph ../dot-graph --library-docs graphviz ../graphviz --library-docs graph ../graph --library-docs draw ../draw --library-docs font ../font --library-docs color ../color --library-docs geom2d ../geom2d --library-docs viz ../viz \
                --conventions ../conventions.md
DOCS_GRAPHIO_VIZ := --lib lib --library graphio/viz --out docs/lib/graphio-viz --basis-docs ../basis \
                    --library-docs collections ../collections --library-docs graphio ../graphio --library-docs graphviz ../graphviz --library-docs graph ../graph --library-docs draw ../draw --library-docs font ../font --library-docs color ../color --library-docs geom2d ../geom2d \
                    --conventions ../conventions.md
DOCS_PRETTY_REPL := --lib lib --library pretty/repl --out docs/lib/pretty-repl --basis-docs ../basis --library-docs unicode ../unicode --library-docs pretty ../pretty --conventions ../conventions.md
DOCS_TENSOR_IO := --lib lib --library tensor/io --out docs/lib/tensor-io --basis-docs ../basis \
                  --library-docs binary ../binary --library-docs io ../io --library-docs zip ../zip --library-docs json ../json --library-docs tensor ../tensor \
                  --conventions ../conventions.md
DOCS_TENSOR_IMAGE := --lib lib --library tensor/image --out docs/lib/tensor-image --basis-docs ../basis --library-docs tensor ../tensor --library-docs image ../image --conventions ../conventions.md
DOCS_TENSOR_AUDIO := --lib lib --library tensor/audio --out docs/lib/tensor-audio --basis-docs ../basis --library-docs tensor ../tensor --library-docs audio ../audio --conventions ../conventions.md
DOCS_TENSOR_RELATION := --lib lib --library tensor/relation --out docs/lib/tensor-relation --basis-docs ../basis --library-docs tensor ../tensor --library-docs relation ../relation --conventions ../conventions.md
DOCS_TENSOR_REALINF := --lib lib --library tensor/realinf --out docs/lib/tensor-realinf --basis-docs ../basis --library-docs tensor ../tensor --library-docs math/algebra ../math/algebra --library-docs math/realinf ../math/realinf --conventions ../conventions.md
DOCS_SPARSE_EXACT := --lib lib --library sparse/exact --out docs/lib/sparse-exact --basis-docs ../basis \
                     --library-docs collections ../collections --library-docs random ../random --library-docs rational ../rational --library-docs math/algebra ../math/algebra \
                     --conventions ../conventions.md
DOCS_SPARSE_IO := --lib lib --library sparse/io --out docs/lib/sparse-io --basis-docs ../basis \
                  --library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs io ../io --library-docs compress ../compress --library-docs zip ../zip --library-docs tensor ../tensor --library-docs tensor/io ../tensor-io --library-docs sparse ../sparse \
                  --conventions ../conventions.md
DOCS_SPARSE_PLOT := --lib lib --library sparse/plot --out docs/lib/sparse-plot --basis-docs ../basis \
                    --library-docs collections ../collections --library-docs color ../color --library-docs geom2d ../geom2d --library-docs font ../font --library-docs image ../image --library-docs draw ../draw --library-docs viz ../viz --library-docs plot ../plot --library-docs tensor ../tensor --library-docs sparse ../sparse \
                    --conventions ../conventions.md
DOCS_FFT_AUTOGRAD := --lib lib --library fft/autograd --out docs/lib/fft-autograd --basis-docs ../basis \
                     --library-docs collections ../collections --library-docs math/float ../math/float --library-docs tensor ../tensor --library-docs autograd ../autograd --library-docs fft ../fft \
                     --conventions ../conventions.md
DOCS_FFT_PLOT := --lib lib --library fft/plot --out docs/lib/fft-plot --basis-docs ../basis \
                 --library-docs collections ../collections --library-docs color ../color --library-docs geom2d ../geom2d --library-docs font ../font --library-docs image ../image --library-docs draw ../draw --library-docs viz ../viz --library-docs plot ../plot --library-docs math/float ../math/float --library-docs tensor ../tensor --library-docs fft ../fft \
                 --conventions ../conventions.md
DOCS_NN_ONNX := --lib lib --library nn/onnx --out docs/lib/nn-onnx --basis-docs ../basis \
                --library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs io ../io --library-docs math/float ../math/float --library-docs protobuf ../protobuf --library-docs tensor ../tensor --library-docs nn ../nn \
                --conventions ../conventions.md
DOCS_NN_LLM := --lib lib --library nn/llm --out docs/lib/nn-llm --basis-docs ../basis \
               --library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs random ../random --library-docs pretty ../pretty --library-docs io ../io --library-docs json ../json --library-docs tensor ../tensor --library-docs tensor/io ../tensor-io --library-docs nn ../nn --library-docs nlp ../nlp --library-docs nlp/tokenizers ../nlp-tokenizers \
               --conventions ../conventions.md
DOCS_NN_WHISPER := --lib lib --library nn/whisper --out docs/lib/nn-whisper --basis-docs ../basis \
                   --library-docs collections ../collections --library-docs binary ../binary --library-docs io ../io --library-docs json ../json --library-docs audio ../audio --library-docs tensor ../tensor --library-docs tensor/io ../tensor-io --library-docs nlp ../nlp --library-docs nlp/tokenizers ../nlp-tokenizers --library-docs nlp/speech ../nlp-speech --library-docs nn ../nn --library-docs nn/llm ../nn-llm \
                   --conventions ../conventions.md
DOCS_ASTRO_IO := --lib lib --library astro/io --out docs/lib/astro-io --basis-docs ../basis \
                 --library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs io ../io --library-docs compress ../compress --library-docs checksum ../checksum --library-docs pretty ../pretty --library-docs json ../json --library-docs xml ../xml --library-docs geom3d ../geom3d --library-docs stats/core ../stats-core --library-docs math/float ../math/float --library-docs astro ../astro \
                 --conventions ../conventions.md
DOCS_ASTRO_EPHEM := --lib lib --library astro/ephem --out docs/lib/astro-ephem --basis-docs ../basis \
                    --library-docs binary ../binary --library-docs io ../io --library-docs math/float ../math/float --library-docs astro ../astro \
                    --conventions ../conventions.md
DOCS_ASTRO_HEALPIX := --lib lib --library astro/healpix --out docs/lib/astro-healpix --basis-docs ../basis \
                      --library-docs collections ../collections --library-docs unicode ../unicode --library-docs math/float ../math/float --library-docs random ../random --library-docs fft ../fft --library-docs astro ../astro --library-docs astro/io ../astro-io \
                      --conventions ../conventions.md
DOCS_ASTRO_PLOT := --lib lib --library astro/plot --out docs/lib/astro-plot --basis-docs ../basis \
                   --library-docs collections ../collections --library-docs color ../color --library-docs geom2d ../geom2d --library-docs image ../image --library-docs font ../font --library-docs draw ../draw --library-docs viz ../viz --library-docs plot ../plot --library-docs astro ../astro --library-docs astro/io ../astro-io --library-docs astro/ephem ../astro-ephem --library-docs astro/healpix ../astro-healpix \
                   --conventions ../conventions.md
DOCS_ASTRO_RELATION := --lib lib --library astro/relation --out docs/lib/astro-relation --basis-docs ../basis \
                       --library-docs collections ../collections --library-docs calendar ../calendar --library-docs relation ../relation --library-docs astro ../astro --library-docs astro/io ../astro-io \
                       --conventions ../conventions.md
DOCS_BIO_IO := --lib lib --library bio/io --out docs/lib/bio-io --basis-docs ../basis \
               --library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs checksum ../checksum --library-docs digest ../digest --library-docs compress ../compress --library-docs io ../io --library-docs pretty ../pretty --library-docs json ../json --library-docs xml ../xml --library-docs bio ../bio \
               --conventions ../conventions.md
DOCS_BIO_PLOT := --lib lib --library bio/plot --out docs/lib/bio-plot --basis-docs ../basis \
                 --library-docs collections ../collections --library-docs color ../color --library-docs geom2d ../geom2d --library-docs font ../font --library-docs draw ../draw --library-docs viz ../viz --library-docs plot ../plot --library-docs bio ../bio --library-docs bio/io ../bio-io \
                 --conventions ../conventions.md
DOCS_BIO_GRAPH := --lib lib --library bio/graph --out docs/lib/bio-graph --basis-docs ../basis \
                  --library-docs collections ../collections --library-docs graph ../graph --library-docs bio ../bio --library-docs bio/io ../bio-io \
                  --conventions ../conventions.md
DOCS_BIO_RELATION := --lib lib --library bio/relation --out docs/lib/bio-relation --basis-docs ../basis \
                     --library-docs collections ../collections --library-docs relation ../relation --library-docs bio ../bio --library-docs bio/io ../bio-io \
                     --conventions ../conventions.md
DOCS_CHEM_IO := --lib lib --library chem/io --out docs/lib/chem-io --basis-docs ../basis \
                --library-docs collections ../collections --library-docs unicode ../unicode --library-docs binary ../binary --library-docs digest ../digest --library-docs graph ../graph --library-docs geom3d ../geom3d --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs source ../source --library-docs io ../io --library-docs compress ../compress --library-docs json ../json --library-docs xml ../xml --library-docs chem ../chem \
                --conventions ../conventions.md
DOCS_CHEM_DRAW := --lib lib --library chem/draw --out docs/lib/chem-draw --basis-docs ../basis \
                  --library-docs collections ../collections --library-docs color ../color --library-docs geom2d ../geom2d --library-docs geom3d ../geom3d --library-docs font ../font --library-docs image ../image --library-docs draw ../draw --library-docs svg ../svg --library-docs svg/draw ../svg-draw --library-docs viz ../viz --library-docs chem ../chem --library-docs chem/io ../chem-io \
                  --conventions ../conventions.md
DOCS_GIS_IO := --lib lib --library gis/io --out docs/lib/gis-io --basis-docs ../basis \
               --library-docs gis ../gis --library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs compress ../compress --library-docs checksum ../checksum --library-docs json ../json --library-docs xml ../xml --library-docs zip ../zip --library-docs calendar ../calendar --library-docs io ../io --library-docs protobuf ../protobuf \
               --conventions ../conventions.md
DOCS_GIS_SQLITE := --lib lib --library gis/sqlite --out docs/lib/gis-sqlite --basis-docs ../basis \
                   --library-docs gis ../gis --library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs json ../json --library-docs sqlite ../sqlite \
                   --conventions ../conventions.md
DOCS_GIS_RASTER := --lib lib --library gis/raster --out docs/lib/gis-raster --basis-docs ../basis \
                   --library-docs gis ../gis --library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs image ../image --library-docs tiff ../tiff --library-docs io ../io \
                   --conventions ../conventions.md
DOCS_GIS_VIZ := --lib lib --library gis/viz --out docs/lib/gis-viz --basis-docs ../basis \
                --library-docs gis ../gis --library-docs collections ../collections --library-docs random ../random --library-docs color ../color --library-docs geom2d ../geom2d --library-docs font ../font --library-docs image ../image --library-docs draw ../draw --library-docs viz ../viz \
                --conventions ../conventions.md
DOCS_GIS_GEOIP := --lib lib --library gis/geoip --out docs/lib/gis-geoip --basis-docs ../basis \
                  --library-docs gis ../gis --library-docs binary ../binary --library-docs collections ../collections --library-docs net/addr ../net-addr --library-docs io ../io \
                  --conventions ../conventions.md
DOCS_GIS_NETWORK := --lib lib --library gis/network --out docs/lib/gis-network --basis-docs ../basis \
                    --library-docs gis ../gis --library-docs graph ../graph --library-docs collections ../collections --library-docs geom2d ../geom2d \
                    --conventions ../conventions.md
DOCS_GIS_NETWORK_IO := --lib lib --library gis/network/io --out docs/lib/gis-network-io --basis-docs ../basis \
                       --library-docs gis ../gis --library-docs gis/io ../gis-io --library-docs gis/network ../gis-network --library-docs collections ../collections --library-docs json ../json \
                       --conventions ../conventions.md
DOCS_ML_IO := --lib lib --library ml/io --out docs/lib/ml-io --basis-docs ../basis \
              --library-docs collections ../collections --library-docs unicode ../unicode --library-docs io ../io --library-docs json ../json --library-docs xml ../xml --library-docs tensor ../tensor --library-docs tensor/io ../tensor-io --library-docs sparse ../sparse --library-docs math/float ../math/float --library-docs stats/core ../stats-core --library-docs ml ../ml \
              --conventions ../conventions.md
DOCS_ML_RELATION := --lib lib --library ml/relation --out docs/lib/ml-relation --basis-docs ../basis \
                    --library-docs collections ../collections --library-docs unicode ../unicode --library-docs tensor ../tensor --library-docs math/float ../math/float --library-docs stats/core ../stats-core --library-docs relation ../relation --library-docs ml ../ml \
                    --conventions ../conventions.md
DOCS_ML_PLOT := --lib lib --library ml/plot --out docs/lib/ml-plot --basis-docs ../basis \
                --library-docs collections ../collections --library-docs color ../color --library-docs geom2d ../geom2d --library-docs font ../font --library-docs image ../image --library-docs draw ../draw --library-docs viz ../viz --library-docs plot ../plot --library-docs tensor ../tensor --library-docs math/float ../math/float --library-docs stats/core ../stats-core --library-docs ml ../ml \
                --conventions ../conventions.md
DOCS_STATS_CORE := --lib lib --library stats/core --out docs/lib/stats-core --basis-docs ../basis \
                   --library-docs collections ../collections --library-docs random ../random --library-docs math/float ../math/float \
                   --conventions ../conventions.md
DOCS_STATS_MULTIVAR := --lib lib --library stats/multivar --out docs/lib/stats-multivar --basis-docs ../basis \
                       --library-docs collections ../collections --library-docs random ../random --library-docs tensor ../tensor --library-docs sparse ../sparse --library-docs math/algebra ../math/algebra --library-docs math/float ../math/float --library-docs stats/core ../stats-core \
                       --conventions ../conventions.md
DOCS_STATS_RELATION := --lib lib --library stats/relation --out docs/lib/stats-relation --basis-docs ../basis \
                       --library-docs collections ../collections --library-docs unicode ../unicode --library-docs calendar ../calendar --library-docs tensor ../tensor --library-docs math/float ../math/float --library-docs stats/core ../stats-core --library-docs relation ../relation --library-docs stats ../stats \
                       --conventions ../conventions.md
DOCS_STATS_IO := --lib lib --library stats/io --out docs/lib/stats-io --basis-docs ../basis \
                 --library-docs collections ../collections --library-docs unicode ../unicode --library-docs io ../io --library-docs json ../json --library-docs tensor ../tensor --library-docs tensor/io ../tensor-io --library-docs math/float ../math/float --library-docs stats/core ../stats-core --library-docs stats ../stats \
                 --conventions ../conventions.md
DOCS_STATS_PLOT := --lib lib --library stats/plot --out docs/lib/stats-plot --basis-docs ../basis \
                   --library-docs collections ../collections --library-docs color ../color --library-docs geom2d ../geom2d --library-docs font ../font --library-docs image ../image --library-docs draw ../draw --library-docs viz ../viz --library-docs plot ../plot --library-docs tensor ../tensor --library-docs math/algebra ../math/algebra --library-docs stats/core ../stats-core --library-docs stats ../stats \
                   --conventions ../conventions.md
DOCS_NLP_TOKENIZERS := --lib lib --library nlp/tokenizers --out docs/lib/nlp-tokenizers --basis-docs ../basis \
                       --library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs binary ../binary --library-docs random ../random --library-docs regex ../regex --library-docs json ../json --library-docs io ../io --library-docs protobuf ../protobuf --library-docs nlp ../nlp \
                       --conventions ../conventions.md
DOCS_NLP_MORPH := --lib lib --library nlp/morph --out docs/lib/nlp-morph --basis-docs ../basis \
                  --library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs io ../io --library-docs compress ../compress --library-docs nlp ../nlp \
                  --conventions ../conventions.md
DOCS_NLP_SPEECH := --lib lib --library nlp/speech --out docs/lib/nlp-speech --basis-docs ../basis \
                   --library-docs collections ../collections --library-docs unicode ../unicode --library-docs binary ../binary --library-docs io ../io --library-docs xml ../xml --library-docs audio ../audio --library-docs math/float ../math/float --library-docs tensor ../tensor --library-docs fft ../fft --library-docs nlp ../nlp \
                   --conventions ../conventions.md
DOCS_NLP_DRAW := --lib lib --library nlp/draw --out docs/lib/nlp-draw --basis-docs ../basis \
                 --library-docs unicode ../unicode --library-docs color ../color --library-docs geom2d ../geom2d --library-docs font ../font --library-docs image ../image --library-docs draw ../draw --library-docs viz ../viz --library-docs audio ../audio --library-docs nlp ../nlp --library-docs nlp/tokenizers ../nlp-tokenizers --library-docs nlp/speech ../nlp-speech \
                 --conventions ../conventions.md
DOCS_NLP_RELATION := --lib lib --library nlp/relation --out docs/lib/nlp-relation --basis-docs ../basis \
                     --library-docs collections ../collections --library-docs relation ../relation --library-docs nlp ../nlp --library-docs nlp/morph ../nlp-morph --library-docs nlp/speech ../nlp-speech \
                     --conventions ../conventions.md
DOCS_MESH_CSG := --lib lib --library mesh/csg --out docs/lib/mesh-csg --basis-docs ../basis \
                 --library-docs collections ../collections --library-docs rational ../rational --library-docs geom2d ../geom2d --library-docs geom3d ../geom3d --library-docs mesh ../mesh \
                 --conventions ../conventions.md
DOCS_MESH_GEOM := --lib lib --library mesh/geom --out docs/lib/mesh-geom --basis-docs ../basis \
                  --library-docs collections ../collections --library-docs random ../random --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs geom2d ../geom2d --library-docs geom3d ../geom3d --library-docs tensor ../tensor --library-docs sparse ../sparse --library-docs graph ../graph --library-docs mesh ../mesh \
                  --conventions ../conventions.md
DOCS_MESH_IO := --lib lib --library mesh/io --out docs/lib/mesh-io --basis-docs ../basis \
                --library-docs collections ../collections --library-docs binary ../binary --library-docs unicode ../unicode --library-docs source ../source --library-docs io ../io --library-docs compress ../compress --library-docs zip ../zip --library-docs json ../json --library-docs xml ../xml --library-docs image ../image --library-docs png ../png --library-docs jpeg ../jpeg --library-docs geom3d ../geom3d --library-docs mesh ../mesh --library-docs mesh/geom ../mesh-geom \
                --conventions ../conventions.md
DOCS_MESH_DRAW := --lib lib --library mesh/draw --out docs/lib/mesh-draw --basis-docs ../basis \
                  --library-docs collections ../collections --library-docs random ../random --library-docs color ../color --library-docs geom2d ../geom2d --library-docs geom3d ../geom3d --library-docs font ../font --library-docs image ../image --library-docs draw ../draw --library-docs viz ../viz --library-docs mesh ../mesh --library-docs mesh/geom ../mesh-geom \
                  --conventions ../conventions.md
DOCS_UNITS_TENSOR := --lib lib --library units/tensor --out docs/lib/units-tensor --basis-docs ../basis --library-docs units ../units --library-docs rational ../rational --library-docs tensor ../tensor --library-docs autograd ../autograd --conventions ../conventions.md
DOCS_UNITS_REALINF := --lib lib --library units/realinf --out docs/lib/units-realinf --basis-docs ../basis --library-docs units ../units --library-docs rational ../rational --library-docs math/realinf ../math/realinf --conventions ../conventions.md
DOCS_UNITS_RELATION := --lib lib --library units/relation --out docs/lib/units-relation --basis-docs ../basis --library-docs units ../units --library-docs collections ../collections --library-docs pretty ../pretty --library-docs relation ../relation --conventions ../conventions.md
DOCS_UNITS_PLOT := --lib lib --library units/plot --out docs/lib/units-plot --basis-docs ../basis --library-docs units ../units --library-docs collections ../collections --library-docs color ../color --library-docs geom2d ../geom2d --library-docs draw ../draw --library-docs viz ../viz --library-docs plot ../plot --conventions ../conventions.md
DOCS_WIN32_MODEL := --lib lib --library ffi/win32/model --out docs/lib/ffi/win32/model --basis-docs ../../../basis \
                    --library-docs ffi/win32/common ../common --library-docs unicode ../../../unicode \
                    --conventions ../../../conventions.md
DOCS_WIN32_MOCK := --lib lib --library ffi/win32/mock --out docs/lib/ffi/win32/mock --basis-docs ../../../basis \
                   --library-docs ffi/win32/common ../common --library-docs ffi/win32/model ../model \
                   --conventions ../../../conventions.md
DOCS_WIN32_SDL_DRIVER := --lib lib --library ffi/win32/sdldriver --out docs/lib/ffi/win32/sdldriver --basis-docs ../../../basis \
                         --library-docs sdl ../../../sdl --library-docs ffi/marshal ../../marshal --library-docs ffi/win32/common ../common --conventions ../../../conventions.md
DOCS_WIN32_COMMON := --lib lib --library ffi/win32/common --out docs/lib/ffi/win32/common --basis-docs ../../../basis \
                     --conventions ../../../conventions.md
DOCS_SDL := --lib lib --library sdl --out docs/lib/sdl --basis-docs ../basis \
            --library-docs ffi/runtime ../ffi/runtime --library-docs ffi/marshal ../ffi/marshal --conventions ../conventions.md
DOCS_WIN32_NATIVE := --lib lib --library ffi/win32/native --out docs/lib/ffi/win32/native --basis-docs ../../../basis \
                     --library-docs ffi/win32/common ../common --library-docs ffi/marshal ../../marshal --library-docs ffi/runtime ../../runtime \
                     --conventions ../../../conventions.md
DOCS_FFI_RUNTIME := --lib lib --library ffi/runtime --out docs/lib/ffi/runtime --basis-docs ../../basis \
                    --library-docs ffi/marshal ../marshal --conventions ../../conventions.md
DOCS_FFI_MARSHAL := --lib lib --library ffi/marshal --out docs/lib/ffi/marshal --basis-docs ../../basis \
                    --library-docs unicode ../../unicode --library-docs binary ../../binary --conventions ../../conventions.md
DOCS_FFI_MODEL := --lib lib --library ffi/model --out docs/lib/ffi/model --basis-docs ../../basis \
                  --library-docs collections ../../collections --library-docs json ../../json --library-docs language/c ../../language/c \
                  --conventions ../../conventions.md
DOCS_C := --lib lib --library language/c --out docs/lib/language/c --basis-docs ../../basis \
          --library-docs collections ../../collections --library-docs io ../../io --library-docs unicode ../../unicode --conventions ../../conventions.md
# traditional C preprocessing of another language's text (the haskell2010
# roadmap's M20)
DOCS_CPP := --lib lib --library language/cpp --out docs/lib/language/cpp --basis-docs ../../basis \
            --library-docs language/c ../c --library-docs collections ../../collections --library-docs io ../../io --library-docs unicode ../../unicode --conventions ../../conventions.md
# rhc's front end and Core (docs/plans/language/haskell98.md, M8)
DOCS_HASKELL := --lib lib --library language/haskell --out docs/lib/language/haskell --basis-docs ../../basis \
                --library-docs collections ../../collections --library-docs binary ../../binary --library-docs unicode ../../unicode --library-docs source ../../source --library-docs rational ../../rational --library-docs language/cpp ../cpp \
                --conventions ../../conventions.md
# rprolog's solver libraries and front end (docs/plans/language/prolog.md)
DOCS_RATIONAL := --lib lib --library rational --out docs/lib/rational --basis-docs ../basis \
                 --conventions ../conventions.md
DOCS_BDD := --lib lib --library bdd --out docs/lib/bdd --basis-docs ../basis \
            --library-docs collections ../collections --conventions ../conventions.md
DOCS_SIMPLEX := --lib lib --library simplex --out docs/lib/simplex --basis-docs ../basis \
                --library-docs collections ../collections --library-docs rational ../rational --conventions ../conventions.md
DOCS_FD := --lib lib --library fd --out docs/lib/fd --basis-docs ../basis \
           --library-docs collections ../collections --conventions ../conventions.md
DOCS_PROLOG := --lib lib --library language/prolog --out docs/lib/language/prolog --basis-docs ../../basis \
               --library-docs collections ../../collections --library-docs binary ../../binary \
               --library-docs unicode ../../unicode --library-docs rational ../../rational \
               --library-docs bdd ../../bdd --library-docs simplex ../../simplex --library-docs fd ../../fd \
               --library-docs source ../../source \
               --conventions ../../conventions.md
# rscheme's front end, expander, Core IR, and runtime (docs/plans/language/scheme.md)
DOCS_SCHEME := --lib lib --library language/scheme --out docs/lib/language/scheme --basis-docs ../../basis \
               --library-docs collections ../../collections --library-docs binary ../../binary \
               --library-docs unicode ../../unicode --library-docs rational ../../rational \
               --library-docs math/float ../../math/float --library-docs sexpr ../../sexpr \
               --conventions ../../conventions.md
# rlisp's front end, expander, Core IR, and runtime (docs/plans/language/lisp.md)
DOCS_LISP := --lib lib --library language/lisp --out docs/lib/language/lisp --basis-docs ../../basis \
             --library-docs collections ../../collections --library-docs binary ../../binary \
             --library-docs unicode ../../unicode --library-docs rational ../../rational \
             --library-docs math/float ../../math/float --library-docs bdd ../../bdd --library-docs random ../../random \
             --library-docs io ../../io --library-docs sexpr ../../sexpr \
             --conventions ../../conventions.md
docs_concurrent = --lib lib --library $(1) --out docs/lib/$(1) --basis-docs ../../basis \
                  $(foreach l,$(filter-out $(1),$(CONCURRENT_LIBS)),--library-docs $(l) ../$(notdir $(l))) \
                  --conventions ../../conventions.md
# the libraries of docs/plans/repl.md (The libraries), each in
# docs/lib/NAME (DOC_LIBS). The heading of the library's
# README.md is its name, on its pages and in the overview below.
docs_lib = --lib lib --library $(1) --out docs/lib/$(1) --basis-docs ../basis \
           $(if $(filter source,$(1)),--library-docs unicode ../unicode) \
           $(if $(filter io,$(1)),--library-docs binary ../binary) \
           $(if $(filter suffix,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode) \
           $(if $(filter sexpr,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs source ../source --library-docs pretty ../pretty) \
           $(if $(filter encoding,$(1)),--library-docs unicode ../unicode) \
           $(if $(filter pretty,$(1)),--library-docs unicode ../unicode) \
           $(if $(filter idna,$(1)),--library-docs unicode ../unicode) \
           $(if $(filter uri,$(1)),--library-docs unicode ../unicode --library-docs idna ../idna --library-docs net/addr ../net-addr) \
           $(if $(filter json,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs pretty ../pretty --library-docs source ../source --library-docs io ../io) \
           $(if $(filter terminal,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs io ../io) \
           $(if $(filter markdown,$(1)),--library-docs collections ../collections --library-docs pretty ../pretty --library-docs unicode ../unicode --library-docs entities ../entities --library-docs source ../source --library-docs io ../io) \
           $(if $(filter regex,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode) \
           $(if $(filter compiler,$(1)),--library-docs unicode ../unicode --library-docs collections ../collections) \
           $(if $(filter zmtp,$(1)),--library-docs collections ../collections --library-docs binary ../binary --library-docs net/addr ../net-addr --library-docs net ../net) \
           $(if $(filter jsonrpc,$(1)),--library-docs json ../json) \
           $(if $(filter lsp,$(1)),--library-docs jsonrpc ../jsonrpc --library-docs json ../json --library-docs unicode ../unicode --library-docs uri ../uri) \
           $(if $(filter dap,$(1)),--library-docs jsonrpc ../jsonrpc --library-docs json ../json) \
           $(if $(filter compress,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs digest ../digest --library-docs checksum ../checksum) \
           $(if $(filter archive,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs calendar ../calendar --library-docs pretty ../pretty --library-docs io ../io) \
           $(if $(filter crypto,$(1)),--library-docs binary ../binary --library-docs digest ../digest) \
           $(if $(filter pki,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs uri ../uri --library-docs idna ../idna --library-docs digest ../digest --library-docs calendar ../calendar --library-docs pretty ../pretty --library-docs asn1 ../asn1 --library-docs crypto ../crypto --library-docs net/addr ../net-addr --library-docs io ../io) \
           $(if $(filter tls,$(1)),--library-docs binary ../binary --library-docs unicode ../unicode --library-docs digest ../digest --library-docs calendar ../calendar --library-docs pretty ../pretty --library-docs collections ../collections --library-docs crypto ../crypto --library-docs pki ../pki --library-docs net/addr ../net-addr --library-docs net ../net) \
           $(if $(filter quic,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs digest ../digest --library-docs crypto ../crypto --library-docs net/addr ../net-addr --library-docs net ../net --library-docs tls ../tls) \
           $(if $(filter http,$(1)),--library-docs collections ../collections --library-docs io ../io --library-docs binary ../binary --library-docs unicode ../unicode --library-docs uri ../uri --library-docs digest ../digest --library-docs calendar ../calendar --library-docs json ../json --library-docs compress ../compress --library-docs crypto ../crypto --library-docs net/addr ../net-addr --library-docs net ../net --library-docs tls ../tls --library-docs quic ../quic) \
           $(if $(filter zip,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs digest ../digest --library-docs random ../random --library-docs checksum ../checksum --library-docs calendar ../calendar --library-docs compress ../compress --library-docs pretty ../pretty --library-docs io ../io --library-docs archive ../archive --library-docs crypto ../crypto) \
           $(if $(filter arj,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs encoding ../encoding --library-docs calendar ../calendar --library-docs checksum ../checksum --library-docs compress ../compress --library-docs pretty ../pretty --library-docs io ../io --library-docs archive ../archive) \
           $(if $(filter lha,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs calendar ../calendar --library-docs checksum ../checksum --library-docs compress ../compress --library-docs pretty ../pretty --library-docs io ../io --library-docs archive ../archive) \
           $(if $(filter 7z,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs digest ../digest --library-docs random ../random --library-docs checksum ../checksum --library-docs calendar ../calendar --library-docs compress ../compress --library-docs pretty ../pretty --library-docs io ../io --library-docs archive ../archive --library-docs crypto ../crypto) \
           $(if $(filter tar,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs calendar ../calendar --library-docs compress ../compress --library-docs pretty ../pretty --library-docs io ../io --library-docs archive ../archive) \
           $(if $(filter xmldsig,$(1)),--library-docs binary ../binary --library-docs unicode ../unicode --library-docs digest ../digest --library-docs calendar ../calendar --library-docs xml ../xml --library-docs crypto ../crypto --library-docs pki ../pki) \
           $(if $(filter formula,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs calendar ../calendar --library-docs stats/core ../stats-core) \
           $(if $(filter opc,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs uri ../uri --library-docs digest ../digest --library-docs random ../random --library-docs calendar ../calendar --library-docs pretty ../pretty --library-docs io ../io --library-docs crypto ../crypto --library-docs archive ../archive --library-docs zip ../zip --library-docs xml ../xml --library-docs xmldsig ../xmldsig) \
           $(if $(filter ooxml,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs calendar ../calendar --library-docs pretty ../pretty --library-docs xml ../xml --library-docs xsd ../xsd --library-docs color ../color --library-docs geom2d ../geom2d --library-docs image ../image --library-docs zip ../zip --library-docs opc ../opc --library-docs mathml ../mathml --library-docs formula ../formula) \
           $(if $(filter odf,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs calendar ../calendar --library-docs pretty ../pretty --library-docs xml ../xml --library-docs svg ../svg --library-docs color ../color --library-docs geom2d ../geom2d --library-docs geom3d ../geom3d --library-docs image ../image --library-docs zip ../zip --library-docs xmldsig ../xmldsig --library-docs relaxng ../relaxng --library-docs mathml ../mathml --library-docs formula ../formula --library-docs odf/package ../odf-package) \
           $(if $(filter mathml,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs entities ../entities --library-docs pretty ../pretty --library-docs xml ../xml --library-docs relaxng ../relaxng --library-docs css ../css) \
           $(if $(filter rdf,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs uri ../uri --library-docs pretty ../pretty --library-docs xml ../xml --library-docs xdm ../xdm --library-docs xsd ../xsd --library-docs regex ../regex --library-docs json ../json --library-docs digest ../digest --library-docs random ../random --library-docs calendar ../calendar --library-docs source ../source --library-docs csv ../csv) \
           $(if $(filter riff,$(1)),--library-docs binary ../binary --library-docs encoding ../encoding) \
           $(if $(filter ogg,$(1)),--library-docs binary ../binary --library-docs unicode ../unicode --library-docs checksum ../checksum) \
           $(if $(filter midi,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs pretty ../pretty --library-docs json ../json --library-docs xml ../xml --library-docs rational ../rational --library-docs riff ../riff --library-docs io ../io) \
           $(if $(filter audio,$(1)),--library-docs binary ../binary --library-docs random ../random --library-docs rational ../rational --library-docs math/float ../math/float) \
           $(if $(filter wav,$(1)),--library-docs binary ../binary --library-docs io ../io --library-docs riff ../riff --library-docs audio ../audio) \
           $(if $(filter flac,$(1)),--library-docs binary ../binary --library-docs io ../io --library-docs unicode ../unicode --library-docs digest ../digest --library-docs checksum ../checksum --library-docs ogg ../ogg --library-docs audio ../audio) \
           $(if $(filter binfmt,$(1)),--library-docs binary ../binary --library-docs unicode ../unicode --library-docs digest ../digest) \
           $(if $(filter x64,$(1)),--library-docs binary ../binary) \
           $(if $(filter native,$(1)),--library-docs binary ../binary --library-docs x64 ../x64 --library-docs aarch64 ../aarch64) \
           $(if $(filter link,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs aarch64 ../aarch64 --library-docs binfmt ../binfmt) \
           $(if $(filter exif,$(1)),--library-docs binary ../binary --library-docs collections ../collections) \
           $(if $(filter xml,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs uri ../uri --library-docs entities ../entities --library-docs pretty ../pretty --library-docs source ../source --library-docs io ../io --library-docs css ../css) \
           $(if $(filter xlink,$(1)),--library-docs uri ../uri --library-docs xml ../xml) \
           $(if $(filter xinclude,$(1)),--library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs uri ../uri --library-docs xml ../xml) \
           $(if $(filter xdm,$(1)),--library-docs collections ../collections --library-docs binary ../binary --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs uri ../uri --library-docs xml ../xml) \
           $(if $(filter xpath,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs regex ../regex --library-docs random ../random --library-docs uri ../uri --library-docs encoding ../encoding --library-docs json ../json --library-docs xml ../xml --library-docs xdm ../xdm) \
           $(if $(filter xsd,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs regex ../regex --library-docs uri ../uri --library-docs xml ../xml --library-docs xdm ../xdm --library-docs xpath ../xpath) \
           $(if $(filter relaxng,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs uri ../uri --library-docs pretty ../pretty --library-docs xml ../xml --library-docs xdm ../xdm --library-docs xsd ../xsd --library-docs io ../io) \
           $(if $(filter xquery,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs uri ../uri --library-docs xml ../xml --library-docs xdm ../xdm --library-docs xpath ../xpath --library-docs xsd ../xsd) \
           $(if $(filter xslt,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs regex ../regex --library-docs uri ../uri --library-docs xml ../xml --library-docs xdm ../xdm --library-docs xpath ../xpath --library-docs xsd ../xsd) \
           $(if $(filter xproc,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs regex ../regex --library-docs binary ../binary --library-docs digest ../digest --library-docs encoding ../encoding --library-docs uri ../uri --library-docs json ../json --library-docs xml ../xml --library-docs xinclude ../xinclude --library-docs xdm ../xdm --library-docs xpath ../xpath --library-docs xsd ../xsd --library-docs relaxng ../relaxng --library-docs xquery ../xquery --library-docs xslt ../xslt) \
           $(if $(filter color,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode) \
           $(if $(filter geom3d,$(1)),--library-docs geom2d ../geom2d) \
           $(if $(filter css,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs pretty ../pretty --library-docs color ../color --library-docs source ../source --library-docs io ../io) \
           $(if $(filter html,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs entities ../entities --library-docs pretty ../pretty --library-docs xml ../xml --library-docs uri ../uri --library-docs css ../css --library-docs source ../source --library-docs io ../io) \
           $(if $(filter icc,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs digest ../digest --library-docs color ../color --library-docs encoding ../encoding) \
           $(if $(filter image,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs color ../color --library-docs icc ../icc) \
           $(if $(filter png,$(1)),--library-docs binary ../binary --library-docs checksum ../checksum --library-docs compress ../compress --library-docs icc ../icc --library-docs exif ../exif --library-docs image ../image --library-docs io ../io) \
           $(if $(filter jpeg,$(1)),--library-docs binary ../binary --library-docs icc ../icc --library-docs exif ../exif --library-docs image ../image --library-docs io ../io) \
           $(if $(filter tiff,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs compress ../compress --library-docs icc ../icc --library-docs exif ../exif --library-docs image ../image --library-docs io ../io --library-docs jpeg ../jpeg) \
           $(if $(filter opentype,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs encoding ../encoding --library-docs unicode ../unicode --library-docs geom2d ../geom2d) \
           $(if $(filter font,$(1)),--library-docs unicode ../unicode --library-docs collections ../collections --library-docs binary ../binary --library-docs checksum ../checksum --library-docs color ../color --library-docs geom2d ../geom2d --library-docs opentype ../opentype --library-docs image ../image --library-docs io ../io) \
           $(if $(filter draw,$(1)),--library-docs collections ../collections --library-docs color ../color --library-docs geom2d ../geom2d --library-docs geom3d ../geom3d --library-docs opentype ../opentype --library-docs font ../font --library-docs image ../image) \
           $(if $(filter svg,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs uri ../uri --library-docs pretty ../pretty --library-docs compress ../compress --library-docs xml ../xml --library-docs xlink ../xlink --library-docs color ../color --library-docs geom2d ../geom2d --library-docs css ../css --library-docs io ../io) \
           $(if $(filter pdf,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs digest ../digest --library-docs compress ../compress --library-docs xml ../xml --library-docs color ../color --library-docs geom2d ../geom2d --library-docs icc ../icc --library-docs image ../image --library-docs jpeg ../jpeg --library-docs tiff ../tiff --library-docs opentype ../opentype --library-docs pretty ../pretty --library-docs io ../io) \
           $(if $(filter calendar,$(1)),--library-docs collections ../collections --library-docs binary ../binary --library-docs rational ../rational --library-docs unicode ../unicode --library-docs io ../io) \
           $(if $(filter astro,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs calendar ../calendar --library-docs units ../units --library-docs geom3d ../geom3d --library-docs stats/core ../stats-core --library-docs math/algebra ../math/algebra --library-docs math/float ../math/float --library-docs tensor ../tensor --library-docs random ../random) \
           $(if $(filter viz,$(1)),--library-docs collections ../collections --library-docs random ../random --library-docs color ../color --library-docs geom2d ../geom2d --library-docs font ../font --library-docs image ../image --library-docs draw ../draw) \
           $(if $(filter plot,$(1)),--library-docs collections ../collections --library-docs random ../random --library-docs color ../color --library-docs geom2d ../geom2d --library-docs geom3d ../geom3d --library-docs math/float ../math/float --library-docs stats/core ../stats-core --library-docs font ../font --library-docs image ../image --library-docs draw ../draw --library-docs viz ../viz) \
           $(if $(filter graphviz,$(1)),--library-docs collections ../collections --library-docs random ../random --library-docs color ../color --library-docs geom2d ../geom2d --library-docs geom3d ../geom3d --library-docs tensor ../tensor --library-docs sparse ../sparse --library-docs font ../font --library-docs image ../image --library-docs draw ../draw --library-docs viz ../viz --library-docs graph ../graph) \
           $(if $(filter finance,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs random ../random --library-docs checksum ../checksum --library-docs digest ../digest --library-docs math/algebra ../math/algebra --library-docs math/float ../math/float --library-docs stats/core ../stats-core --library-docs tensor ../tensor --library-docs calendar ../calendar --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl) \
           $(if $(filter logic,$(1)),--library-docs collections ../collections --library-docs binary ../binary --library-docs unicode ../unicode --library-docs pretty ../pretty --library-docs bdd ../bdd --library-docs source ../source --library-docs dot ../dot --library-docs logic/rewrite ../logic-rewrite --library-docs logic/sat ../logic-sat) \
           $(if $(filter graph,$(1)),--library-docs collections ../collections --library-docs random ../random) \
           $(if $(filter dot,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs entities ../entities --library-docs source ../source --library-docs pretty ../pretty --library-docs color ../color) \
           $(if $(filter graphio,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs source ../source --library-docs io ../io --library-docs xml ../xml --library-docs json ../json --library-docs csv ../csv --library-docs pretty ../pretty --library-docs graph ../graph) \
           $(if $(filter tensor,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs rational ../rational --library-docs random ../random --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs math/algebra ../math/algebra --library-docs math/float ../math/float) \
           $(if $(filter sparse,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs rational ../rational --library-docs random ../random --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs io ../io --library-docs tensor ../tensor --library-docs math/algebra ../math/algebra --library-docs sparse/exact ../sparse-exact) \
           $(if $(filter autograd,$(1)),--library-docs collections ../collections --library-docs random ../random --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs math/float ../math/float --library-docs tensor ../tensor) \
           $(if $(filter fft,$(1)),--library-docs collections ../collections --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs random ../random --library-docs math/float ../math/float --library-docs tensor ../tensor --library-docs stats/core ../stats-core) \
           $(if $(filter nn,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs random ../random --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs io ../io --library-docs math/float ../math/float --library-docs tensor ../tensor --library-docs tensor/io ../tensor-io --library-docs autograd ../autograd) \
           $(if $(filter sqlite,$(1)),--library-docs collections ../collections --library-docs binary ../binary --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs json ../json --library-docs calendar ../calendar --library-docs random ../random --library-docs pretty ../pretty --library-docs regex ../regex --library-docs uri ../uri --library-docs source ../source --library-docs io ../io) \
           $(if $(filter csv,$(1)),--library-docs collections ../collections --library-docs source ../source --library-docs io ../io) \
           $(if $(filter protobuf,$(1)),--library-docs binary ../binary --library-docs io ../io) \
           $(if $(filter relation,$(1)),--library-docs collections ../collections --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs random ../random --library-docs json ../json --library-docs calendar ../calendar --library-docs rational ../rational --library-docs sqlite ../sqlite --library-docs csv ../csv --library-docs io ../io --library-docs binary ../binary --library-docs checksum ../checksum --library-docs unicode ../unicode) \
           $(if $(filter cube,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs checksum ../checksum --library-docs json ../json --library-docs xml ../xml --library-docs calendar ../calendar --library-docs stats/core ../stats-core --library-docs rational ../rational --library-docs sqlite ../sqlite --library-docs csv ../csv --library-docs relation ../relation --library-docs formula ../formula --library-docs source ../source) \
           $(if $(filter yaml,$(1)),--library-docs collections ../collections --library-docs binary ../binary --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs json ../json --library-docs pretty ../pretty --library-docs calendar ../calendar --library-docs source ../source --library-docs io ../io) \
           $(if $(filter toml,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs json ../json --library-docs pretty ../pretty --library-docs calendar ../calendar --library-docs source ../source --library-docs io ../io) \
           $(if $(filter ini,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs pretty ../pretty --library-docs json ../json --library-docs source ../source --library-docs io ../io) \
           $(if $(filter asn1,$(1)),--library-docs source ../source --library-docs io ../io --library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs pretty ../pretty --library-docs calendar ../calendar) \
           $(if $(filter sgml,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs encoding ../encoding --library-docs uri ../uri --library-docs entities ../entities --library-docs pretty ../pretty --library-docs source ../source --library-docs io ../io --library-docs xml ../xml) \
           $(if $(filter jupyter,$(1)),--library-docs zmtp ../zmtp --library-docs json ../json --library-docs binary ../binary --library-docs digest ../digest --library-docs crypto ../crypto --library-docs unicode ../unicode) \
           $(if $(filter bio,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs math/algebra ../math/algebra --library-docs math/float ../math/float --library-docs stats/core ../stats-core --library-docs tensor ../tensor --library-docs random ../random --library-docs suffix ../suffix) \
           $(if $(filter chem,$(1)),--library-docs collections ../collections --library-docs checksum ../checksum --library-docs random ../random --library-docs rational ../rational --library-docs math/algebra ../math/algebra --library-docs math/float ../math/float --library-docs math/linalg ../math/linalg --library-docs tensor ../tensor --library-docs graph ../graph --library-docs geom2d ../geom2d --library-docs geom3d ../geom3d --library-docs units ../units --library-docs mesh ../mesh --library-docs source ../source) \
           $(if $(filter gis,$(1)),--library-docs binary ../binary --library-docs collections ../collections --library-docs unicode ../unicode --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs geom2d ../geom2d --library-docs math/float ../math/float) \
           $(if $(filter ml,$(1)),--library-docs collections ../collections --library-docs random ../random --library-docs unicode ../unicode --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs io ../io --library-docs tensor ../tensor --library-docs sparse ../sparse --library-docs math/algebra ../math/algebra --library-docs math/float ../math/float --library-docs stats/core ../stats-core --library-docs stats/multivar ../stats-multivar) \
           $(if $(filter stats,$(1)),--library-docs collections ../collections --library-docs random ../random --library-docs unicode ../unicode --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs tensor ../tensor --library-docs sparse ../sparse --library-docs math/algebra ../math/algebra --library-docs math/float ../math/float --library-docs fft ../fft --library-docs stats/core ../stats-core --library-docs stats/multivar ../stats-multivar --library-docs autograd ../autograd) \
           $(if $(filter nlp,$(1)),--library-docs collections ../collections --library-docs suffix ../suffix --library-docs unicode ../unicode --library-docs binary ../binary --library-docs random ../random --library-docs regex ../regex --library-docs json ../json --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs source ../source --library-docs io ../io) \
           $(if $(filter mesh,$(1)),--library-docs collections ../collections --library-docs random ../random --library-docs geom2d ../geom2d --library-docs geom3d ../geom3d) \
           $(if $(filter units,$(1)),--library-docs collections ../collections --library-docs unicode ../unicode --library-docs rational ../rational --library-docs pretty ../pretty --library-docs pretty/repl ../pretty-repl --library-docs source ../source --library-docs calendar ../calendar) \
           --conventions ../conventions.md

doc_slug = $(subst /,-,$(1))
doc_flags = $(if $(filter calendar/plot,$(1)),$(DOCS_CALENDAR_PLOT),$(if $(filter gis/viz,$(1)),$(DOCS_GIS_VIZ),$(if $(filter nlp/draw,$(1)),$(DOCS_NLP_DRAW),$(if $(filter mesh/draw,$(1)),$(DOCS_MESH_DRAW),$(call docs_lib,$(1))))))

define docs_with_artifacts
	$(RUNEDOC) $(call doc_flags,$(1)) --artifacts-program build/doc-artifacts/$(call doc_slug,$(1))/render.sml $(if $(wildcard docs/lib/$(call doc_slug,$(1))/artifacts.tsv),--existing-manifest docs/lib/$(call doc_slug,$(1))/artifacts.tsv,) && \
	if [ -f build/doc-artifacts/$(call doc_slug,$(1))/render.build ]; then \
	  $(RUNE) --lib lib --units --cache-dir build/cache --build build/doc-artifacts/$(call doc_slug,$(1))/render.build -o build/doc-artifacts/$(call doc_slug,$(1))/render.rbc && \
	  $(RUNEVM_REGISTER) --heap-size 134217728 build/doc-artifacts/$(call doc_slug,$(1))/render.rbc --out build/doc-artifacts/$(call doc_slug,$(1))/out $(if $(wildcard docs/lib/$(call doc_slug,$(1))/artifacts.tsv),--existing-manifest docs/lib/$(call doc_slug,$(1))/artifacts.tsv,) && \
	  $(RUNEDOC) $(call doc_flags,$(1)) --artifacts-dir build/doc-artifacts/$(call doc_slug,$(1))/out; \
	else \
	  $(RUNEDOC) $(call doc_flags,$(1)) $(if $(wildcard docs/lib/$(call doc_slug,$(1))/artifacts.tsv),--artifacts-dir docs/lib/$(call doc_slug,$(1)),); \
	fi
endef
# docs/lib/README.md, the overview of every library above, grouped by the
# Area of its README.md. The order here is the order of the areas and of
# the libraries in one. REL differs from the library's name only for
# test/property/basis, whose pages cannot share test/property: runedoc
# removes from an output directory what it did not write.
DOCS_OVERVIEW := --lib lib --overview docs/lib \
	--library-page basis \
	--library-page collections \
	--library-page binary \
	--library-page checksum \
	--library-page source \
	--library-page io \
	--library-page suffix \
	--library-page random \
	--library-page test/property \
	--library-page test/property/basis test/property-basis \
	--library-page test/unit \
	--library-page test/runner \
	--library-page unicode \
	--library-page encoding \
	--library-page entities \
	--library-page pretty \
	--library-page pretty/repl pretty-repl \
	--library-page markdown \
	--library-page markdown/frontmatter markdown-frontmatter \
	--library-page terminal \
	--library-page json \
	--library-page json/path json-path \
	--library-page yaml \
	--library-page toml \
	--library-page ini \
	--library-page sexpr \
	--library-page csv \
	--library-page protobuf \
	--library-page asn1 \
	--library-page asn1/xer asn1-xer \
	--library-page asn1/jer asn1-jer \
	--library-page formula \
	--library-page opc \
	--library-page ooxml \
	--library-page odf/package odf-package \
	--library-page odf \
	--library-page dot \
	--library-page dot/graph dot-graph \
	--library-page graphio \
	--library-page idna \
	--library-page uri \
	--library-page regex \
	--library-page sgml \
	--library-page xml \
	--library-page xlink \
	--library-page xinclude \
	--library-page xdm \
	--library-page xpath \
	--library-page xsd \
	--library-page relaxng \
	--library-page xquery \
	--library-page xslt \
	--library-page xproc \
	--library-page css \
	--library-page html \
	--library-page mathml \
	--library-page mathml/draw mathml-draw \
	--library-page mathml/eval mathml-eval \
	--library-page xmldsig \
	--library-page rdf \
	--library-page rdf/http rdf-http \
	--library-page concurrent/lock \
	--library-page concurrent/channel \
	--library-page concurrent/task \
	--library-page concurrent/sync \
	--library-page concurrent/scope \
	--library-page concurrent/actor \
	--library-page concurrent/polyml \
	--library-page concurrent/stm \
	--library-page net/addr net-addr \
	--library-page net \
	--library-page net/sim net-sim \
	--library-page tls \
	--library-page quic \
	--library-page http \
	--library-page zmtp \
	--library-page jsonrpc \
	--library-page lsp \
	--library-page dap \
	--library-page jupyter \
	--library-page midi/net midi-net \
	--library-page digest \
	--library-page crypto \
	--library-page pki \
	--library-page compress \
	--library-page archive \
	--library-page zip \
	--library-page arj \
	--library-page lha \
	--library-page 7z \
	--library-page tar \
	--library-page riff \
	--library-page ogg \
	--library-page audio \
	--library-page wav \
	--library-page flac \
	--library-page midi \
	--library-page color \
	--library-page geom2d \
	--library-page geom3d \
	--library-page svg \
	--library-page svg/draw svg-draw \
	--library-page icc \
	--library-page exif \
	--library-page image \
	--library-page png \
	--library-page jpeg \
	--library-page tiff \
	--library-page opentype \
	--library-page font \
	--library-page draw \
	--library-page pdf \
	--library-page pdf/draw pdf-draw \
	--library-page pdf/xmp pdf-xmp \
	--library-page viz \
	--library-page plot \
	--library-page graphviz \
	--library-page dot/viz dot-viz \
	--library-page graphio/viz graphio-viz \
	--library-page chem/draw chem-draw \
	--library-page mesh \
	--library-page mesh/csg mesh-csg \
	--library-page mesh/geom mesh-geom \
	--library-page mesh/io mesh-io \
	--library-page mesh/draw mesh-draw \
	--library-page gis \
	--library-page gis/io gis-io \
	--library-page gis/sqlite gis-sqlite \
	--library-page gis/raster gis-raster \
	--library-page gis/viz gis-viz \
	--library-page gis/geoip gis-geoip \
	--library-page gis/network gis-network \
	--library-page gis/network/io gis-network-io \
	--library-page sqlite \
	--library-page rdf/sqlite rdf-sqlite \
	--library-page relation \
	--library-page cube \
	--library-page math/algebra \
	--library-page math/data \
	--library-page math/nt \
	--library-page math/float \
	--library-page graph \
	--library-page graph/exact graph-exact \
	--library-page graph/sparse graph-sparse \
	--library-page rational \
	--library-page math/realinf \
	--library-page math/poly \
	--library-page math/padic \
	--library-page math/linalg \
	--library-page math/group \
	--library-page math/nf \
	--library-page math/ncalg \
	--library-page math/rep \
	--library-page math/lie \
	--library-page math/commalg \
	--library-page math/funfield \
	--library-page math/topology \
	--library-page math/polytope \
	--library-page math/scheme \
	--library-page math/csa \
	--library-page math/curve \
	--library-page math/modform \
	--library-page math/lfun \
	--library-page math/comb \
	--library-page math/code \
	--library-page math/interp \
	--library-page math/diffeq \
	--library-page math/pde \
	--library-page math/opt \
	--library-page math/opt/io math/opt-io \
	--library-page math/cpsat \
	--library-page math/cpsat/io math/cpsat-io \
	--library-page math/routing \
	--library-page math/routing/io math/routing-io \
	--library-page math/combopt \
	--library-page math/combopt/io math/combopt-io \
	--library-page compat/pari \
	--library-page compat/pari/plot compat/pari-plot \
	--library-page compat/magma/group compat/magma-group \
	--library-page compat/magma/alg compat/magma-alg \
	--library-page compat/magma/rep compat/magma-rep \
	--library-page compat/magma/lie compat/magma-lie \
	--library-page compat/magma/commalg compat/magma-commalg \
	--library-page compat/magma/fields compat/magma-fields \
	--library-page compat/magma/geom compat/magma-geom \
	--library-page compat/magma/arith compat/magma-arith \
	--library-page compat/magma/discrete compat/magma-discrete \
	--library-page compat/magma \
	--library-page compat/nag/base compat/nag-base \
	--library-page compat/nag/core compat/nag-core \
	--library-page compat/nag/linalg compat/nag-linalg \
	--library-page compat/nag/sparsefft compat/nag-sparsefft \
	--library-page compat/nag/interp compat/nag-interp \
	--library-page compat/nag/diffeq compat/nag-diffeq \
	--library-page compat/nag/pde compat/nag-pde \
	--library-page compat/nag/opt compat/nag-opt \
	--library-page compat/nag/stats compat/nag-stats \
	--library-page compat/nag/finance compat/nag-finance \
	--library-page compat/nag \
	--library-page compat/ortools/base compat/ortools-base \
	--library-page compat/ortools/lp compat/ortools-lp \
	--library-page compat/ortools/sat compat/ortools-sat \
	--library-page compat/ortools/flatzinc compat/ortools-flatzinc \
	--library-page compat/ortools/mathopt compat/ortools-mathopt \
	--library-page compat/ortools/routing compat/ortools-routing \
	--library-page compat/ortools/combopt compat/ortools-combopt \
	--library-page compat/ortools \
	--library-page sparse/exact sparse-exact \
	--library-page tensor \
	--library-page tensor/io tensor-io \
	--library-page tensor/image tensor-image \
	--library-page tensor/audio tensor-audio \
	--library-page tensor/relation tensor-relation \
	--library-page tensor/realinf tensor-realinf \
	--library-page sparse \
	--library-page sparse/io sparse-io \
	--library-page sparse/plot sparse-plot \
	--library-page autograd \
	--library-page fft \
	--library-page fft/autograd fft-autograd \
	--library-page fft/plot fft-plot \
	--library-page calendar \
	--library-page calendar/plot calendar-plot \
	--library-page finance \
	--library-page stats/core stats-core \
	--library-page stats/multivar stats-multivar \
	--library-page stats \
	--library-page stats/relation stats-relation \
	--library-page stats/io stats-io \
	--library-page stats/plot stats-plot \
	--library-page logic/rewrite logic-rewrite \
	--library-page logic/sat logic-sat \
	--library-page logic \
	--library-page bdd \
	--library-page fd \
	--library-page simplex \
	--library-page nn \
	--library-page nn/onnx nn-onnx \
	--library-page nn/llm nn-llm \
	--library-page nn/whisper nn-whisper \
	--library-page ml \
	--library-page ml/io ml-io \
	--library-page ml/relation ml-relation \
	--library-page ml/plot ml-plot \
	--library-page compiler \
	--library-page binfmt \
	--library-page binfmt/obj binfmt-obj \
	--library-page x64 \
	--library-page aarch64 \
	--library-page native \
	--library-page link \
	--library-page language/c \
	--library-page language/cpp \
	--library-page language/haskell \
	--library-page language/prolog \
	--library-page language/scheme \
	--library-page language/lisp \
	--library-page ffi/model \
	--library-page ffi/marshal \
	--library-page ffi/runtime \
	--library-page ffi/win32/common \
	--library-page ffi/win32/model \
	--library-page ffi/win32/mock \
	--library-page sdl \
	--library-page ffi/win32/sdldriver \
	--library-page ffi/win32/native \
	--library-page astro \
	--library-page astro/io astro-io \
	--library-page astro/ephem astro-ephem \
	--library-page astro/healpix astro-healpix \
	--library-page astro/plot astro-plot \
	--library-page astro/relation astro-relation \
	--library-page bio \
	--library-page bio/io bio-io \
	--library-page bio/plot bio-plot \
	--library-page bio/graph bio-graph \
	--library-page bio/relation bio-relation \
	--library-page chem \
	--library-page chem/io chem-io \
	--library-page nlp \
	--library-page nlp/tokenizers nlp-tokenizers \
	--library-page nlp/morph nlp-morph \
	--library-page nlp/speech nlp-speech \
	--library-page nlp/draw nlp-draw \
	--library-page nlp/relation nlp-relation \
	--library-page units \
	--library-page units/tensor units-tensor \
	--library-page units/realinf units-realinf \
	--library-page units/relation units-relation \
	--library-page units/plot units-plot

docs: $(RUNEDOC) $(RUNE) $(RUNEVM_REGISTER) FORCE
	$(RUNEDOC) $(DOCS_BASIS)
	$(RUNEDOC) $(DOCS_RANDOM)
	$(RUNEDOC) $(DOCS_RATIONAL)
	$(RUNEDOC) $(DOCS_BDD)
	$(RUNEDOC) $(DOCS_SIMPLEX)
	$(RUNEDOC) $(DOCS_FD)
	$(RUNEDOC) $(DOCS_PROPERTY)
	$(RUNEDOC) $(DOCS_PROPERTY_BASIS)
	$(RUNEDOC) $(DOCS_UNIT)
	$(RUNEDOC) $(DOCS_RUNNER)
	$(RUNEDOC) $(DOCS_C)
	$(RUNEDOC) $(DOCS_CPP)
	$(RUNEDOC) $(DOCS_HASKELL)
	$(RUNEDOC) $(DOCS_PROLOG)
	$(RUNEDOC) $(DOCS_SCHEME)
	$(RUNEDOC) $(DOCS_LISP)
	$(RUNEDOC) $(DOCS_FFI_MODEL)
	$(RUNEDOC) $(DOCS_FFI_MARSHAL)
	$(RUNEDOC) $(DOCS_FFI_RUNTIME)
	$(RUNEDOC) $(DOCS_WIN32_COMMON)
	$(RUNEDOC) $(DOCS_WIN32_MODEL)
	$(RUNEDOC) $(DOCS_WIN32_MOCK)
	$(RUNEDOC) $(DOCS_SDL)
	$(RUNEDOC) $(DOCS_WIN32_SDL_DRIVER)
	$(RUNEDOC) $(DOCS_WIN32_NATIVE)
	$(RUNEDOC) $(DOCS_NET_ADDR)
	$(RUNEDOC) $(DOCS_NET)
	$(RUNEDOC) $(DOCS_NET_SIM)
	$(RUNEDOC) $(DOCS_RDF_HTTP)
	$(RUNEDOC) $(DOCS_RDF_SQLITE)
	$(RUNEDOC) $(DOCS_MIDI_NET)
	$(RUNEDOC) $(DOCS_JSON_PATH)
	$(RUNEDOC) $(DOCS_BINFMT_OBJ)
	$(RUNEDOC) $(DOCS_ASN1_XER)
	$(RUNEDOC) $(DOCS_ASN1_JER)
	$(RUNEDOC) $(DOCS_MARKDOWN_FRONTMATTER)
	$(RUNEDOC) $(DOCS_PRETTY_REPL)
	$(RUNEDOC) $(DOCS_ODF_PACKAGE)
	$(RUNEDOC) $(DOCS_SVG_DRAW)
	$(RUNEDOC) $(DOCS_PDF_DRAW)
	$(RUNEDOC) $(DOCS_PDF_XMP)
	$(RUNEDOC) $(DOCS_MATHML_DRAW)
	$(RUNEDOC) $(DOCS_MATHML_EVAL)
	$(RUNEDOC) $(DOCS_MATH_ALGEBRA)
	$(RUNEDOC) $(DOCS_MATH_DATA)
	$(RUNEDOC) $(DOCS_MATH_NT)
	$(RUNEDOC) $(DOCS_MATH_FLOAT)
	$(RUNEDOC) $(DOCS_MATH_REALINF)
	$(RUNEDOC) $(DOCS_MATH_POLY)
	$(RUNEDOC) $(DOCS_MATH_PADIC)
	$(RUNEDOC) $(DOCS_MATH_LINALG)
	$(RUNEDOC) $(DOCS_MATH_GROUP)
	$(RUNEDOC) $(DOCS_MATH_NF)
	$(RUNEDOC) $(DOCS_MATH_NCALG)
	$(RUNEDOC) $(DOCS_MATH_REP)
	$(RUNEDOC) $(DOCS_MATH_LIE)
	$(RUNEDOC) $(DOCS_MATH_COMMALG)
	$(RUNEDOC) $(DOCS_MATH_FUNFIELD)
	$(RUNEDOC) $(DOCS_MATH_TOPOLOGY)
	$(RUNEDOC) $(DOCS_MATH_POLYTOPE)
	$(RUNEDOC) $(DOCS_MATH_SCHEME)
	$(RUNEDOC) $(DOCS_MATH_CSA)
	$(RUNEDOC) $(DOCS_MATH_CURVE)
	$(RUNEDOC) $(DOCS_MATH_MODFORM)
	$(RUNEDOC) $(DOCS_MATH_LFUN)
	$(RUNEDOC) $(DOCS_MATH_COMB)
	$(RUNEDOC) $(DOCS_MATH_CODE)
	$(RUNEDOC) $(DOCS_MATH_INTERP)
	$(RUNEDOC) $(DOCS_MATH_DIFFEQ)
	$(RUNEDOC) $(DOCS_MATH_PDE)
	$(RUNEDOC) $(DOCS_MATH_OPT)
	$(RUNEDOC) $(DOCS_MATH_OPT_IO)
	$(RUNEDOC) $(DOCS_MATH_CPSAT)
	$(RUNEDOC) $(DOCS_MATH_CPSAT_IO)
	$(RUNEDOC) $(DOCS_MATH_ROUTING)
	$(RUNEDOC) $(DOCS_MATH_ROUTING_IO)
	$(RUNEDOC) $(DOCS_MATH_COMBOPT)
	$(RUNEDOC) $(DOCS_MATH_COMBOPT_IO)
	$(RUNEDOC) $(DOCS_COMPAT_PARI)
	$(RUNEDOC) $(DOCS_COMPAT_PARI_PLOT)
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_GROUP)
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_ALG)
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_REP)
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_LIE)
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_COMMALG)
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_FIELDS)
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_GEOM)
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_ARITH)
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA_DISCRETE)
	$(RUNEDOC) $(DOCS_COMPAT_MAGMA)
	$(RUNEDOC) $(DOCS_COMPAT_NAG_BASE)
	$(RUNEDOC) $(DOCS_COMPAT_NAG_CORE)
	$(RUNEDOC) $(DOCS_COMPAT_NAG_LINALG)
	$(RUNEDOC) $(DOCS_COMPAT_NAG_SPARSEFFT)
	$(RUNEDOC) $(DOCS_COMPAT_NAG_INTERP)
	$(RUNEDOC) $(DOCS_COMPAT_NAG_DIFFEQ)
	$(RUNEDOC) $(DOCS_COMPAT_NAG_PDE)
	$(RUNEDOC) $(DOCS_COMPAT_NAG_OPT)
	$(RUNEDOC) $(DOCS_COMPAT_NAG_STATS)
	$(RUNEDOC) $(DOCS_COMPAT_NAG_FINANCE)
	$(RUNEDOC) $(DOCS_COMPAT_NAG)
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_BASE)
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_LP)
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_SAT)
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_FLATZINC)
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_MATHOPT)
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_ROUTING)
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS_COMBOPT)
	$(RUNEDOC) $(DOCS_COMPAT_ORTOOLS)
	$(RUNEDOC) $(DOCS_LOGIC_REWRITE)
	$(RUNEDOC) $(DOCS_LOGIC_SAT)
	$(RUNEDOC) $(DOCS_GRAPH_EXACT)
	$(RUNEDOC) $(DOCS_GRAPH_SPARSE)
	$(RUNEDOC) $(DOCS_DOT_GRAPH)
	$(RUNEDOC) $(DOCS_DOT_VIZ)
	$(RUNEDOC) $(DOCS_GRAPHIO_VIZ)
	$(RUNEDOC) $(DOCS_TENSOR_IO)
	$(RUNEDOC) $(DOCS_TENSOR_IMAGE)
	$(RUNEDOC) $(DOCS_TENSOR_AUDIO)
	$(RUNEDOC) $(DOCS_TENSOR_RELATION)
	$(RUNEDOC) $(DOCS_TENSOR_REALINF)
	$(RUNEDOC) $(DOCS_SPARSE_EXACT)
	$(RUNEDOC) $(DOCS_SPARSE_IO)
	$(RUNEDOC) $(DOCS_SPARSE_PLOT)
	$(RUNEDOC) $(DOCS_FFT_AUTOGRAD)
	$(RUNEDOC) $(DOCS_FFT_PLOT)
	$(RUNEDOC) $(DOCS_NN_ONNX)
	$(RUNEDOC) $(DOCS_NN_LLM)
	$(RUNEDOC) $(DOCS_NN_WHISPER)
	$(RUNEDOC) $(DOCS_ASTRO_IO)
	$(RUNEDOC) $(DOCS_ASTRO_EPHEM)
	$(RUNEDOC) $(DOCS_ASTRO_HEALPIX)
	$(RUNEDOC) $(DOCS_ASTRO_PLOT)
	$(RUNEDOC) $(DOCS_ASTRO_RELATION)
	$(RUNEDOC) $(DOCS_BIO_IO)
	$(RUNEDOC) $(DOCS_BIO_PLOT)
	$(RUNEDOC) $(DOCS_BIO_GRAPH)
	$(RUNEDOC) $(DOCS_BIO_RELATION)
	$(RUNEDOC) $(DOCS_CHEM_IO)
	$(RUNEDOC) $(DOCS_CHEM_DRAW)
	$(RUNEDOC) $(DOCS_GIS_IO)
	$(RUNEDOC) $(DOCS_GIS_SQLITE)
	$(RUNEDOC) $(DOCS_GIS_RASTER)
	$(RUNEDOC) $(DOCS_GIS_GEOIP)
	$(RUNEDOC) $(DOCS_GIS_NETWORK)
	$(RUNEDOC) $(DOCS_GIS_NETWORK_IO)
	$(RUNEDOC) $(DOCS_ML_IO)
	$(RUNEDOC) $(DOCS_ML_RELATION)
	$(RUNEDOC) $(DOCS_ML_PLOT)
	$(RUNEDOC) $(DOCS_STATS_CORE)
	$(RUNEDOC) $(DOCS_STATS_MULTIVAR)
	$(RUNEDOC) $(DOCS_STATS_RELATION)
	$(RUNEDOC) $(DOCS_STATS_IO)
	$(RUNEDOC) $(DOCS_STATS_PLOT)
	$(RUNEDOC) $(DOCS_NLP_TOKENIZERS)
	$(RUNEDOC) $(DOCS_NLP_MORPH)
	$(RUNEDOC) $(DOCS_NLP_SPEECH)
	$(RUNEDOC) $(DOCS_NLP_RELATION)
	$(RUNEDOC) $(DOCS_MESH_CSG)
	$(RUNEDOC) $(DOCS_MESH_GEOM)
	$(RUNEDOC) $(DOCS_MESH_IO)
	$(RUNEDOC) $(DOCS_UNITS_TENSOR)
	$(RUNEDOC) $(DOCS_UNITS_REALINF)
	$(RUNEDOC) $(DOCS_UNITS_RELATION)
	$(RUNEDOC) $(DOCS_UNITS_PLOT)
	$(foreach l,$(CONCURRENT_LIBS),$(RUNEDOC) $(call docs_concurrent,$(l)) &&) true
	$(foreach l,$(filter-out $(ARTIFACT_LIBS),$(DOC_LIBS)),$(RUNEDOC) $(call docs_lib,$(l)) &&) true
	$(foreach l,$(ARTIFACT_LIBS),$(call docs_with_artifacts,$(l)) &&) true
	$(RUNEDOC) $(DOCS_OVERVIEW)
	$(RUNEDOC) --palette docs/lib/palette

# ---------------------------------------------------------------- Basis Library suite
# tests/basis/README.md. make test-basis is the suite in the configuration
# rune on the runner, and the examples of the documentation that are
# equations (tests/runner/basis.sml). The matrix targets compare Rune with
# other systems and are not part of `make check`; rune-matrix runs each
# program in its own directory, so $(RUNE) goes in absolute.
test-basis: $(RUNE) $(RUNEDOC) vm build/basis-examples/.done bin/rune-test | build/.doctor-check
	$(RUNE_TEST) --tier test-basis

# The examples of the Basis Library's documentation that are equations, a
# program for each signature that has them (runedoc --examples), which the
# runner compiles and runs (tests/runner/basis.sml)
build/basis-examples/.done: $(RUNEDOC) $(wildcard lib/basis/*.sml)
	rm -rf build/basis-examples && mkdir -p build/basis-examples
	$(RUNEDOC) --lib lib --library basis --examples build/basis-examples > build/basis-examples.log 2>&1 \
	  || { cat build/basis-examples.log; exit 1; }
	touch $@

# The tests of the documentation generator (tests/doc), with bin/runedoc.
test-doc: $(RUNEDOC) vm FORCE bin/rune-test
	$(RUNE_TEST) --tier test-doc

# The libraries beside the basis library and rune --library (tests/lib;
# docs/plans/quickcheck.md, D1).
test-lib: $(RUNE) $(RUNEDOC) vm FORCE bin/rune-protocol-check bin/rune-test
	$(RUNE_TEST) --tier test-lib

.PHONY: test-compiler-api
test-compiler-api: $(RUNE) vm FORCE bin/rune-test
	$(RUNE_TEST) --tier test-compiler-api

# The laws of the Basis Library's documentation, each at every structure that
# implements its signature (docs/plans/quickcheck.md, M8): every law holds,
# or tests/basis/law-skips.txt lists it (D12). In the tag check since the
# end of the hunt (M9): the level campaign runs every law, make check (the
# level milestone) a part; RUNE_PROPERTY_DEEP=1 runs the deep mode.
test-laws: $(RUNE) $(RUNEDOC) vm FORCE build/laws/.done bin/rune-test
	$(RUNE_TEST) --tier test-laws

# The programs of the laws, one for each signature with a law (runedoc
# --laws), which the runner compiles and runs (tests/runner/laws.sml)
build/laws/.done: $(RUNEDOC) $(wildcard lib/basis/*.sml)
	rm -rf build/laws && mkdir -p build/laws
	$(RUNEDOC) --lib lib --library basis --laws build/laws > build/laws.log 2>&1 || { cat build/laws.log; exit 1; }
	touch $@

# The same libraries on the hosts, against their own Basis Library (after a
# change to a library, as matrix-quick is after one to lib/basis).
test-lib-hosts: FORCE bin/rune-test
	$(RUNE_TEST) --tier test-lib-hosts

# The laws of the Basis Library's documentation on the other compilers
# (docs/plans/quickcheck.md, D10): the differences from Rune's last run of
# test-laws that tests/basis/law-deviations.txt does not explain. In no
# level, nor in make check-hosts (docs/testing.md, Hosts).
test-laws-hosts: $(RUNEDOC) FORCE bin/rune-test bin/rune-laws-hosts
	RUNEDOC=$(RUNEDOC) bin/rune-laws-hosts

# The scaling guard (tests/runner/scale.sml; docs/testing.md, The scaling
# guard): each shape of big datatype and match compiled at 2,000 and 8,000
# on each path, each stage's instructions and bytes held to growing less
# than six times. check-scale, of the tag check (the level campaign; make
# check runs most of it), takes the shapes and
# paths tests/scale/expected.tsv lists no stage of, and the guard's own
# machinery at 50; scale-nightly the rest, and every shape at 100,000.
.PHONY: check-scale scale-nightly
SCALE_TOOLS := $(RUNE) vm bin/rune-test bin/rune-generate bin/rune-repl.img bin/rune-lsp-oracle.rbc bin/rhc
check-scale: $(SCALE_TOOLS)
	$(RUNE_TEST) --tier check-scale
scale-nightly: $(SCALE_TOOLS)
	$(RUNE_TEST) --tier scale-nightly

# Deterministic budgets on what `runevm --count` reports, for benchmark
# programs, the compiler's compiles (hello, the bootstrap, programs that
# scale the module language) and runedoc (bin/rune-budget; --update
# after a deliberate change): Rune as shipped, bin/rune and bin/runevm, then
# the stack bytecode on runevm-stack against tests/perf/stack. About a minute.
perf-check: $(RUNE) bin/runedoc vm bin/rune.rbc bin/runedoc.rbc bin/rune.stack.rbc bin/runedoc.stack.rbc bin/rune-test bin/rune-budget bin/rune-bench-check | build/.doctor-check
	$(RUNE_TEST) --tier perf-check

# Not in make check: its runs are of the tag nightly (the level campaign),
# since a collection before every allocation makes a few tests quadratic.
# For VM changes, next to `make vm-asan`.
# The Basis Library suite keeps vectors of 200000 elements alive, so it gets
# a longer interval and time limit (about 4 minutes).
# The tested programs run on the stressed VM; the compiler keeps the plain one
# (bin/rune names bin/runevm outright), or every compile would be quadratic too.
GC_STRESS ?= 101
GC_STRESS_BASIS ?= 1009
test-stress: $(RUNE) vm bin/rune-matrix bin/rune-test | build/.doctor-check
	GC_STRESS_BASIS=$(GC_STRESS_BASIS) $(RUNE_TEST) --tier test-stress

# ------------------------------------------------------------- native code
# Native code is made for Linux on x86-64 (docs/native.md). Its tests, of the
# tag test-register-native, are beside the register VM's.
NATIVE_HOST := $(shell [ "$$(uname -s) $$(uname -m)" = "Linux x86_64" ] && echo yes)

ifeq ($(NATIVE_HOST),yes)
# what `rune --native -o PROG` links an executable with (docs/native.md,
# Native executables)
all: native-runtime

# rune's native code (rune --native), as an image beside the program and in
# executables: every program of tests/lang, tests/perf and the Basis Library
# suite against runevm, their debug information, and the compiler as an
# executable compiling itself to bin/rune.rbc's bytes. Of the tag check: in
# the level campaign, and a part of it in make check.
.PHONY: test-register-native
test-register-native: $(RUNE) vm native-runtime bin/rune-test bin/rune-native-check | build/.doctor-native
	$(RUNE_TEST) --tier test-register-native
endif

# runeopt, the translator of the stack bytecode to native code through as and
# cc, is gone (ir-and-optimization M19): what still asks for it is told what
# took its place.
.PHONY: runeopt test-opt test-native
runeopt bin/runeopt bin/runevm-native test-opt test-native:
	@echo "$@: runeopt is gone; rune --native makes native code, and --native of rhc, rprolog, rscheme and rlisp (docs/native.md); make test-register-native tests it" >&2; exit 1

# HOSTS names what `make hosts` installs: the Rune release by default, `all`
# for it and the six SML hosts, or some of rune mlton smlnj-legacy smlnj32
# smlnj-dev polyml mlkit. An SML host needs the tools of doctor's scope
# matrix; the release, a download.
HOSTS ?=
hosts: | $(if $(filter-out rune,$(HOSTS)),build/.doctor-matrix)
	sh scripts/fetch-hosts.sh $(HOSTS)

# The hosts' tests (docs/testing.md, Hosts), run each night and at a
# campaign's close, never by make check. By default (or HOSTS=all) every
# one: the level nightly less the campaign and measure, the hosts' suites
# (the tests tagged host:NAME), as the nightly's jobs hosts, cross and
# oracles run them between them. HOSTS names suites (`make check-hosts
# HOSTS=mlton`), whose tests run with what they wait for: a host's matrix
# report too (matrix/report/HOST), which waits for its configurations and
# Rune's alone. The runner makes what the tests need, a host's builds among
# it. Strict: a missing host is an ERROR here, not a SKIP. Without HOSTS the
# suites of the hosts that no longer build Rune are left out (DROPPED_HOSTS;
# docs/building.md); HOSTS=all, or their names, runs them.
DROPPED_HOSTS := smlnj-legacy smlnj32 smlnj-dev mlkit
.PHONY: check-hosts
check-hosts: all bin/rune-test | build/.doctor-check
	$(RUNE_TEST) --level nightly --strict $(if $(filter-out all,$(HOSTS)),$(foreach h,$(HOSTS),tag:host:$(h)),'!tag:campaign & !tag:measure$(if $(HOSTS),,$(foreach h,$(DROPPED_HOSTS), & !tag:host:$(h)))')

MATRIX_DOCTOR := build/.doctor-mlton build/.doctor-smlnj-legacy build/.doctor-smlnj32 build/.doctor-smlnj-dev build/.doctor-polyml build/.doctor-mlkit build/.doctor-check

matrix-quick: $(RUNE) vm bin/rune-matrix bin/rune-test | $(MATRIX_DOCTOR)
	RUNE=$(abspath $(RUNE_STACK)) RUNEVM=$(abspath $(RUNEVM)) \
	  bin/rune-matrix -j $(JOBS) --configs rune,xc1

matrix: $(RUNE) vm bin/rune-matrix bin/rune-test | $(MATRIX_DOCTOR)
	RUNE=$(abspath $(RUNE_STACK)) RUNEVM=$(abspath $(RUNEVM)) \
	  bin/rune-matrix -j $(JOBS) --configs all

# The wall-clock times of tests/perf (tests/out/perf/wall.md): `rune` is Rune
# as shipped, bin/rune and bin/runevm at its default JIT level; the stack VM
# is the configuration rune:stack (PERF_CONFIGS=rune,rune:stack,hosts).
PERF_CONFIGS ?= all

perf: $(RUNE) vm bin/rune-matrix bin/rune-test | $(MATRIX_DOCTOR)
	RUNE=$(abspath $(RUNE_STACK)) RUNEVM=$(abspath $(RUNEVM)) \
	  RUNE_NEW=$(abspath $(RUNE)) RUNEVM_NEW=$(abspath $(RUNEVM_REGISTER)) \
	  bin/rune-matrix --perf --configs $(PERF_CONFIGS)

# ---------------------------------------------------------------- bootstrap
# Stage 0 exists only to compile the compiler that ships. It reads a private
# copy of the Basis, links to its files. The compiler that builds it is the first of these
# (scripts/boot-host.sh), unless BOOTHOST names one:
#   rune    the release (RUNE_BOOT_VERSION, v0.3; $(RUNE_RELEASE), by its
#           versioned directory) compiles these sources against the Basis
#           in the release. build/bootstrap/rune-host.rbc is that image and
#           runs on the release's runevm. It emits this tree's bytecode,
#           which runs on bin/runevm.
#   polyml  bin/rune-polyml, then bin/runevm
#   mlton   bin/rune-mlton, then bin/runevm
#   previous  only when BOOTHOST names it: bin/rune.rbc as it is, when the
#           instruction set is the one it was built with
#           (build/bootstrap/previous.isa); else the first of the three
# The other host builds (smlnj-legacy, smlnj32, smlnj-dev, mlkit) also emit
# this tree's bytecode, when BOOTHOST names them.
# Stage 1 is that image ($(BOOTSTRAP_RUNE)). It writes bin/rune.rbc, the
# register bytecode dist ships.
# bin/rune-boot runs stage 1 on bin/runevm and is what bin/rune names;
# `bootstrap` checks that stage 1 reproduces itself byte for byte.
# check-cross knows that build as `boot`.
BOOT_LIB := build/bootstrap/lib
BOOT_BASIS := $(BOOT_LIB)/basis
# Remade by every make that needs stage 0, and replaced only when the chosen
# compiler changes, so a different BOOTHOST is noticed and a repeat is not
# a rebuild of the image.
.PHONY: boot-host-force
boot-host-force:
# The pin of the release, remade so too: what was built with another
# release's image or runs another release's VM is made again.
build/bootstrap/release: boot-host-force
	@mkdir -p build/bootstrap
	@t=$@.tmp.$$$$; echo '$(RUNE_BOOT_VERSION)' > $$t && { cmp -s $$t $@ && rm -f $$t || mv -f $$t $@; }
build/bootstrap/boot.host: boot-host-force scripts/boot-host.sh scripts/fetch-hosts.sh
	@mkdir -p build/bootstrap
	@t=$@.tmp.$$$$; BOOTHOST='$(BOOTHOST)' BOOTHOST_NOFETCH='$(strip $(DRY_MAKE))' $(if $(filter previous,$(BOOTHOST)),ISA_STAMP="$$(cat $(ISA_OUT) | cksum)") \
	  sh scripts/boot-host.sh --select > $$t && { cmp -s $$t $@ && rm -f $$t || mv -f $$t $@; } || { rm -f $$t; exit 1; }
# The release wrapper passes --lib of the Basis it shipped. A --lib here
# would replace that, so this recipe leaves the release's library in place.
build/bootstrap/rune-host.rbc: $(RUNE_RELEASE)/bin/rune $(BOOT_SRCS)
	@mkdir -p build/bootstrap
	$(RUNE_RELEASE)/bin/rune -o $@ $(BOOT_SRCS)
build/bootstrap/rune-build.rbc: $(RUNE_RELEASE)/bin/rune
bin/rune-stage0: build/bootstrap/boot.host build/bootstrap/release Makefile
	@mkdir -p bin
	set -e; \
	host=$$(cat build/bootstrap/boot.host); \
	if [ "$$host" = rune ]; then \
	  $(MAKE) build/bootstrap/rune-host.rbc; \
	  vm='$(RUNE_RELEASE)/bin/runevm'; \
	  [ -x "$$vm" ]; \
	  printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "%s" --heap-size $(RUNE_HEAP) "$$d/../build/bootstrap/rune-host.rbc" "$$@"\n' "$$vm" > $@; \
	elif [ "$$host" = previous ]; then \
	  printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" --heap-size $(RUNE_HEAP) "$$d/../build/bootstrap/rune.rbc" --lib "$$d/../lib" "$$@"\n' > $@; \
	else \
	  $(MAKE) bin/rune-$$host; \
	  printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/rune-%s" "$$@"\n' "$$host" > $@; \
	fi
	chmod +x $@
$(BOOT_BASIS)/.linked: $(wildcard lib/basis/*)
	set -e; rm -rf $(BOOT_BASIS); mkdir -p $(BOOT_BASIS); \
	for f in lib/basis/*; do \
	  ln -s "$(CURDIR)/$$f" "$(BOOT_BASIS)/$$(basename "$$f")"; \
	done; \
	touch $@
build/bootstrap/rune.rbc: bin/rune-stage0 $(BOOT_BASIS)/.linked $(BOOT_SRCS) build/bootstrap/boot.host build/bootstrap/release
	@mkdir -p build/bootstrap
	@host=$$(cat build/bootstrap/boot.host); \
	if [ "$$host" = rune ]; then $(MAKE) build/bootstrap/rune-host.rbc; fi
	if [ "$$(cat build/bootstrap/boot.host)" = previous ]; then cp bin/rune.rbc $@; \
	else bin/rune-stage0 --lib $(BOOT_LIB) --lint --mid-roundtrip -o $@ $(BOOT_SRCS); fi
# Stage 0 is this tree's bytecode whichever bootstrap compiler emitted it.
bin/rune-bootstrap: build/bootstrap/rune.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" --heap-size $(RUNE_HEAP) "$$d/../build/bootstrap/rune.rbc" --lib "$$d/../lib" "$$@"\n' > $@
	chmod +x $@

# The compiler that ships: stage 0, running on runevm, compiling the same
# sources to register bytecode, through rune.build, as every way of building
# it does (check-reproducible): a library rune.build names (libraries
# unicode json digest) is found under --lib, and its files are named so in
# the bytes, where the other systems' list names them from here. dist packs
# this file. build/bootstrap/previous.isa is the instruction set it was built
# with, for a stage 0 of BOOTHOST=previous.
bin/rune.rbc: $(BOOTSTRAP_RUNE) $(BOOT_SRCS) rune.plan $(wildcard lib/basis/*.sml lib/basis/library.build)
	$(BOOTSTRAP_RUNE) --lint --mid-roundtrip --build rune.build --whole --no-cache -o $@
	@mkdir -p build/bootstrap && cat $(ISA_OUT) | cksum > build/bootstrap/previous.isa

# The same compiler in the stack bytecode, which runevm-stack runs: what the
# suites of the stack VM and its budgets are made of.
bin/rune.stack.rbc: $(BOOTSTRAP_RUNE) $(BOOT_SRCS) rune.plan $(wildcard lib/basis/*.sml lib/basis/library.build)
	$(BOOTSTRAP_RUNE) --target=stack --lint --mid-roundtrip --build rune.build --whole --no-cache -o $@

# bin/rune making the register bytecode of runtime/register
# The suites through runtime/register's first loop (docs/plans/middle-end.md, M5): the
# tests of the language, allocation and the bootstrap against runevm-stack, and
# the Basis Library.
test-register: bin/runevm $(RUNE) vm bin/rune.stack.rbc bin/rune-test
	$(RUNE_TEST) --tier test-register

# The suites through runtime/register with every function given to the JIT
# (--jit=all; docs/plans/jit.md, M3, M4): tests/lang on a wrapper that
# passes the option; every program of tests/lang and tests/perf, and the
# primitives on their edge cases, printing and counting the same
# interpreted and compiled (tests/runner/oracles.sml (jit)); the Basis Library suite
# as rune:jit; the executable memory of the system layer (--jit-check);
# and a recursion 200,000 deep under a machine stack of 1 MB, which holds
# the driver to never nesting, compiled at load and while tiering up and
# invalidating (M6).
build/register/x64_test: tests/register/x64_test.c runtime/register/jit/x64.c runtime/register/jit/x64.h $(SYS_ALONE) $(RT_HDRS) Makefile
	@mkdir -p build/register
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tests/register/x64_test.c runtime/register/jit/x64.c $(SYS_ALONE) $(SYS_ALONE_LIBS)
build/register/x64_fail_test: tests/register/x64_fail_test.c tests/register/allocation_probe.h tests/register/trampoline_probe.h runtime/register/jit/x64.c runtime/register/jit/x64.h runtime/register/jit/asm_x64.c runtime/register/jit/asm.h Makefile
	@mkdir -p build/register
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tests/register/x64_fail_test.c
build/register/a64_fail_test: tests/register/a64_fail_test.c tests/register/allocation_probe.h tests/register/trampoline_probe.h runtime/register/jit/a64.c runtime/register/jit/a64.h runtime/register/jit/asm_a64.c runtime/register/jit/asm.h Makefile
	@mkdir -p build/register
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tests/register/a64_fail_test.c
build/register/a64_test: tests/register/a64_test.c runtime/register/jit/a64.c runtime/register/jit/a64.h $(RT_HDRS) Makefile
	@mkdir -p build/register
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tests/register/a64_test.c runtime/register/jit/a64.c
build/register/masm_test: tests/register/masm_test.c runtime/register/jit/masm.c runtime/register/jit/x64.c runtime/register/jit/asm_x64.c $(SYS_ALONE) $(RT_HDRS) $(JIT_HDRS) runtime/census/census.h Makefile
	@mkdir -p build/register
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tests/register/masm_test.c runtime/register/jit/masm.c runtime/register/jit/x64.c runtime/register/jit/asm_x64.c $(SYS_ALONE) $(SYS_ALONE_LIBS)
# division by a constant (functors-units M1): the plans' steps run against
# C's division, on this machine and, built as the aarch64 VM is, under qemu
# (make portability, make test-portability)
build/register/divconst_test: tests/register/divconst_test.c runtime/register/jit/divplan.h runtime/register/jit/masm.c runtime/register/jit/x64.c runtime/register/jit/asm_x64.c $(SYS_ALONE) $(RT_HDRS) $(JIT_HDRS) runtime/census/census.h Makefile
	@mkdir -p build/register
	$(CC) $(CFLAGS) $(RT_INC) -o $@ tests/register/divconst_test.c runtime/register/jit/masm.c runtime/register/jit/x64.c runtime/register/jit/asm_x64.c $(SYS_ALONE) $(SYS_ALONE_LIBS)
build/register/divconst_test-aarch64.bin: tests/register/divconst_test.c runtime/register/jit/divplan.h runtime/register/jit/masm.c runtime/register/jit/a64.c runtime/register/jit/asm_a64.c $(SYS_ALONE) $(RT_HDRS) Makefile | build/.doctor-portability
	@mkdir -p build/register
	$(A64CC) $(CFLAGS) $(A64FLAGS) $(RT_INC) -o $@ tests/register/divconst_test.c runtime/register/jit/masm.c runtime/register/jit/a64.c runtime/register/jit/asm_a64.c $(SYS_ALONE) -pthread
build/register/divconst_test-aarch64: build/register/divconst_test-aarch64.bin Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec %s "$$d/divconst_test-aarch64.bin" "$$@"\n' '$(QEMUA64) -L $(A64ROOT)' > $@
	chmod +x $@
bin/runevm-jit: bin/runevm Makefile
	printf '#!/bin/sh\nexec "$(ROOT)/bin/runevm" --jit=all "$$@"\n' > $@
	chmod +x $@
bin/runevm-opt: bin/runevm Makefile
	printf '#!/bin/sh\nexec "$(ROOT)/bin/runevm" --jit=all --jit-tier=2 "$$@"\n' > $@
	chmod +x $@
test-register-jit: bin/runevm-jit bin/runevm-opt $(LOW_LEVEL_BINS) $(RUNE) vm bin/runevm-gcbits bin/runevm-census bin/rune-heap-check bin/rune-measure bin/rune-test
	$(RUNE_TEST) --tier test-register-jit
test-register-jit-steps: bin/runevm-jit bin/runevm-opt $(LOW_LEVEL_BINS) $(RUNE) bin/rune-test
	$(RUNE_TEST) --tier test-register-jit-steps

bin/rune-boot: bin/rune.rbc Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\n$(RUNE_I)exec "$$d/runevm" --heap-size $(RUNE_HEAP) "$$d/rune.rbc" --lib "$$d/../lib" "$$@"\n' > $@
	chmod +x $@

bin/rune: bin/rune-boot
	ln -sf rune-boot $@

boot: bin/rune

# runedoc compiled by the self-hosted compiler.
DOC_SRCS := build/config.sml $(SOURCES_DOC) src/main/rune-hooks.sml src/main/runedoc-rune-main.sml

bin/runedoc.rbc: bin/rune bin/rune.rbc $(DOC_SRCS)
	bin/rune -o $@ $(DOC_SRCS)

# runedoc in the stack bytecode, which the budgets of runevm-stack measure
# (bin/rune-budget --stack).
bin/runedoc.stack.rbc: bin/rune bin/rune.rbc $(DOC_SRCS)
	bin/rune --target=stack -o $@ $(DOC_SRCS)

bin/runedoc-boot: bin/runedoc.rbc Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" --heap-size $(RUNE_HEAP) "$$d/runedoc.rbc" --lib "$$d/../lib" "$$@"\n' > $@
	chmod +x $@

bin/runedoc: bin/runedoc-boot
	ln -sf runedoc-boot $@

runedoc: bin/runedoc

bootstrap: bin/rune-boot bin/rune.stack.rbc bin/rune-test
	$(RUNE_TEST) --tier bootstrap

check test test-all test-register test-register-jit test-stress test-heap test-windows test-portability perf-check: export RUNEVM_INTINF = sml
# The test runner (docs/plans/unit-testing.md, M3; docs/testing.md, Running
# the tests): the inventory of tests/runner over lib/test/runner, compiled
# by $(RUNE) and run on the register VM with its JIT.
RUNNER_SRCS := tests/runner/sh.sml tests/runner/canary.sml tests/runner/langchecks.sml tests/runner/lang.sml tests/runner/models.sml tests/runner/hosts.sml tests/runner/children.sml tests/runner/matrixmodel.sml tests/runner/basis.sml tests/runner/laws.sml \
               tests/runner/hostsuites.sml tests/runner/hostoutputs.sml tests/runner/libhosts.sml tests/runner/hostchecks.sml \
               tests/runner/migration.sml \
               tests/runner/librarymodel.sml tests/runner/buildchecks.sml tests/runner/bytecode.sml tests/runner/windowsdir.sml tests/runner/nativechecks.sml tests/runner/nativefaults.sml tests/runner/native.sml \
               tests/runner/matrixprobe.sml tests/runner/matrixhost.sml tests/runner/smlscan.sml tests/runner/programselect.sml tests/runner/hostlaws.sml tests/runner/matrixfaults.sml \
               tests/runner/docchecks.sml tests/runner/mutants.sml tests/runner/docfaults.sml \
               tests/runner/matrixload.sml tests/runner/matrixprepare.sml tests/runner/matrixsuite.sml tests/runner/matrixprogram.sml tests/runner/matrixperf.sml tests/runner/matrixexecutionfaults.sml tests/runner/matrixcachefaults.sml tests/runner/matrix.sml \
               tests/runner/tracecheck.sml tests/runner/heapchecks.sml tests/runner/censustrace.sml tests/runner/heapfaults.sml tests/runner/jitdumpcheck.sml tests/runner/heap.sml \
               examples/benchmarks/shared/catalog.sml tests/runner/budgets.sml tests/runner/budgetfaults.sml tests/runner/benchcases.sml tests/runner/benchchecks.sml \
               tests/runner/benchmarkrun.sml tests/runner/benchmarkextras.sml tests/runner/benchmarkfaults.sml tests/runner/benchmarkmeasurement.sml tests/runner/inventorytests.sml tests/runner/benchmarks.sml \
               tests/runner/scenarios.sml tests/runner/installchecks.sml tests/runner/binaryfixtures.sml tests/runner/archivecheck.sml tests/runner/distchecks.sml tests/runner/vscodechecks.sml tests/runner/scenariojobs.sml \
               tests/runner/cacheplant.sml tests/runner/incrementalfixtures.sml tests/runner/incremental.sml tests/runner/cachefacts.sml tests/runner/cacheflags.sml tests/runner/cachechecks.sml tests/runner/warmchecks.sml tests/runner/storechecks.sml tests/runner/incrementalextra.sml tests/runner/intinfjobs.sml tests/runner/measurementjobs.sml tests/runner/gmpjobs.sml \
               tests/runner/exampleprojects.sml tests/runner/nativeleft.sml tests/runner/oracles.sml tests/runner/thunks.sml tests/runner/fibers.sml tests/runner/tools.sml tests/runner/nativelines.sml tests/runner/hscore.sml tests/runner/terminaljobs.sml tests/runner/protocols.sml tests/runner/vmchecks.sml tests/runner/vmoracles.sml tests/runner/topology.sml tests/runner/windowschecks.sml tests/runner/vmstate.sml tests/runner/vmcrafted.sml tests/runner/vmfiles.sml tests/runner/iotests.sml tests/runner/compilermutantlist.sml tests/runner/cachemutantlist.sml tests/runner/compilermutants.sml tests/runner/schedulertests.sml tests/runner/runtimemutants.sml tests/runner/concurrent.sml tests/runner/workers.sml tests/runner/concurrency.sml tests/runner/platformfaults.sml tests/runner/windowsjobs.sml tests/runner/portability.sml \
               tests/runner/ffimodeljobs.sml tests/runner/ffijobs.sml tests/runner/guard.sml \
               tests/runner/hsconformance.sml tests/runner/hslang.sml tests/runner/hsroundtrip.sml \
               tests/runner/hssyntax.sml tests/runner/hsnames.sml tests/runner/hslibrary.sml tests/runner/hsmutantlist.sml tests/runner/hsmutants.sml \
               tests/runner/hsmeta.sml tests/runner/hsgen.sml tests/runner/hsreduce.sml tests/runner/hsinterp.sml tests/runner/hsdesugar.sml tests/runner/hssimplify.sml tests/runner/hsperf.sml tests/runner/hslint.sml tests/runner/hssource.sml tests/runner/hscorpus.sml \
               tests/runner/hsoracles.sml tests/runner/hsfilter.sml tests/runner/hsoracles2010.sml tests/runner/hsrhccorpus.sml tests/runner/hslazyports.sml tests/runner/hscorpusrun.sml tests/runner/hsrhccorpus2010.sml tests/runner/hssimplifyfigures.sml tests/runner/hssnapshot.sml tests/runner/hsiface.sml tests/runner/hschecks.sml tests/runner/hsunits.sml tests/runner/hsstanding.sml \
               tests/runner/hslanguage.sml tests/runner/hsguards.sml tests/runner/hsffi.sml \
               tests/runner/plchecks.sml tests/runner/scmchecks.sml tests/runner/clchecks.sml \
               tests/runner/scale.sml tests/runner/gate.sml tests/runner/main.sml
bin/rune-test.rbc: $(RUNE) $(RUNNER_SRCS) FORCE \
                   $(wildcard lib/collections/*.sml lib/checksum/*.sml lib/io/*.sml lib/unicode/*.sml lib/test/runner/*.sml lib/test/unit/*.sml lib/test/property/*.sml lib/random/*.sml lib/terminal/*.sml lib/json/*.sml lib/binary/*.sml lib/digest/*.sml)
	$(RUNE) --library collections --library checksum --library io --library unicode --library test/runner --library json --library binary --library digest --library test/unit $(RUNNER_SRCS) -o $@
# The runner's jobs run at RUNE_LINT=2 unless it is set, and run bin/rhc with
# no store (RHC_STORE empty, the haskell98 roadmap's D58), so that none
# writes a .rhc beside a test's program; a job that tests the store names
# one of its own (--store) or unsets RHC_STORE in a directory of its own.
# They run bin/rhc under Haskell 98 unless they name a language
# (RHC_PIN, the haskell2010 roadmap's D3): a 2010 job passes
# --language=haskell2010, so that the default's flip (G3) moves no job.
# The wrappers of the runner's other entries set it too, since each execs
# bin/rune-test.rbc with its caller's environment: bin/rune-scenarios
# (scenarios/dist/rhc compiles Haskell 98 with the installed rhc),
# bin/rune-windows and bin/rune-terminal (which run that scenario),
# bin/rune-matrix, bin/rune-suite, bin/rune-bench-check, bin/rune-laws-hosts
# and bin/rune-doc-check (its mutants); hs/language/environment holds them to it.
RHC_PIN := RHC_LANGUAGE=haskell98\nexport RHC_LANGUAGE\n
bin/rune-test: bin/rune-test.rbc bin/runevm Makefile bin/rune-generate bin/rune-inventory
	printf '#!/bin/sh\nd=$$(dirname "$$0")\n: "$${RUNE_LINT=2}"\nexport RUNE_LINT\nRHC_STORE=\nexport RHC_STORE\nRPROLOG_STORE=\nexport RPROLOG_STORE\nRSCHEME_STORE=\nexport RSCHEME_STORE\nRLISP_STORE=\nexport RLISP_STORE\n$(RHC_PIN)exec "$$d/runevm" "$$d/rune-test.rbc" "$$@"\n' > $@
	chmod +x $@

# The syntax of Haskell 98 in lib/language/haskell (the haskell98 roadmap's
# M11): the driver of its tests, tests/hs/syntax/README.md, and their jobs,
# tests/runner/hssyntax.sml.
HS_SYNTAX_SRCS := lib/language/haskell/library.build lib/language/haskell/syntax.build $(wildcard lib/language/haskell/*.sml) \
                  tests/hs/syntax/driver.build tests/hs/syntax/generate.sml tests/hs/syntax/driver.sml
check-tools: bin/rune-hs-syntax
bin/rune-hs-syntax.rbc: $(RUNE) $(HS_SYNTAX_SRCS) FORCE
	$(RUNE) -O2 --build tests/hs/syntax/driver.build -o $@
	touch $@
bin/rune-hs-syntax: bin/rune-hs-syntax.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" "$$d/rune-hs-syntax.rbc" "$$@"\n' > $@
	chmod +x $@
.PHONY: test-hs-syntax
test-hs-syntax: $(RUNE) vm bin/rune-hs-syntax bin/rune-test
	$(RUNE_TEST) --tier test-hs-syntax

# Individual SML native checks avoid rebuilding the complete test inventory
# in every worker process. Scheduling and requirements remain in rune-test.
NATIVE_CHECK_SRCS := tests/runner/sh.sml tests/runner/children.sml tests/runner/bytecode.sml \
                     tests/runner/nativechecks.sml tests/runner/nativechecks-main.sml
bin/rune-native-check.rbc: $(RUNE) $(NATIVE_CHECK_SRCS) FORCE
	$(RUNE) --library test/runner --library binary --library digest $(NATIVE_CHECK_SRCS) -o $@
bin/rune-native-check: bin/rune-native-check.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" "$$d/rune-native-check.rbc" "$$@"\n' > $@
	chmod +x $@

# Bounded heap/census actions share the same runner metadata and supervisor.
HEAP_CHECK_SRCS := tests/runner/sh.sml tests/runner/children.sml tests/runner/bytecode.sml \
                   tests/runner/tracecheck.sml tests/runner/heapchecks.sml tests/runner/censustrace.sml \
                   tests/runner/heapfaults.sml tests/runner/jitdumpcheck.sml tests/runner/heap.sml tests/runner/heapchecks-main.sml
bin/rune-heap-check.rbc: $(RUNE) $(HEAP_CHECK_SRCS) FORCE
	$(RUNE) --library test/runner --library test/unit $(HEAP_CHECK_SRCS) -o $@
bin/rune-heap-check: bin/rune-heap-check.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-heap-check.rbc" "$$@"\n' > $@
	chmod +x $@

HOST_LAWS_SRCS := tests/runner/sh.sml tests/runner/hosts.sml tests/runner/hostsuites.sml tests/runner/children.sml tests/runner/windowsdir.sml \
                  tests/runner/matrixmodel.sml tests/runner/matrixprobe.sml tests/runner/matrixhost.sml \
                  tests/runner/smlscan.sml tests/runner/programselect.sml tests/runner/hostlaws.sml
bin/rune-laws-hosts.rbc: $(RUNE) $(HOST_LAWS_SRCS) tests/runner/hostlaws-main.sml FORCE
	$(RUNE) --library test/runner --library test/unit $(HOST_LAWS_SRCS) tests/runner/hostlaws-main.sml -o $@
bin/rune-laws-hosts: bin/rune-laws-hosts.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\n$(RHC_PIN)exec "$$d/runevm" "$$d/rune-laws-hosts.rbc" "$$@"\n' > $@
	chmod +x $@

DOC_CHECK_SRCS := $(HOST_LAWS_SRCS) tests/runner/bytecode.sml tests/runner/docchecks.sml \
                  tests/runner/mutants.sml tests/runner/docfaults.sml tests/runner/docchecks-main.sml
bin/rune-doc-check.rbc: $(RUNE) $(DOC_CHECK_SRCS) FORCE
	$(RUNE) --library test/runner --library test/unit $(DOC_CHECK_SRCS) -o $@
bin/rune-doc-check: bin/rune-doc-check.rbc bin/runevm Makefile bin/rune-generate bin/rune-inventory
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\n$(RHC_PIN)exec "$$d/runevm" "$$d/rune-doc-check.rbc" "$$@"\n' > $@
	chmod +x $@
test-mutants: $(RUNEDOC) vm FORCE bin/rune-test bin/rune-doc-check
	bin/rune-doc-check mutants $(if $(filter command line environment,$(origin JOBS)),-j $(JOBS))

# The mutants of the compiler (tests/runner/compilermutants.sml; docs/testing.md,
# Mutants of the compiler): hours, in no level (the nightly's job
# compiler-mutants runs them); the tag check prepares the mutants (make
# check) and builds each (compiler-mutants/built-*, the level campaign).
# COMPILER_MUTANTS=E01,M02
# runs those alone, COMPILER_MUTANTS_SHARD=I/N every N-th from the I-th (the nightly's
# shards); COMPILER_MUTANTS_QUICK=N keeps N items of each part of the corpus.
test-compiler-mutants: $(RUNE) vm basis-cache bin/rune-test bin/rune-incremental bin/rune-repl
	$(RUNE_TEST) --tier test-compiler-mutants

# The coverage guard (tests/runner/guard.sml; docs/testing.md, The coverage
# guard): never part of make check. Its VMs: those of tests/lang's ways built
# with gcov's counters, each from its rule's sources and defines above, with
# -DRUNE_COV so that an exit by _exit keeps them (runtime/sys/sys_posix.c),
# their objects and .gcno files in build/guard/VARIANT/obj; and the register
# VM with -DRUNE_PCCOV, which marks the instructions it runs for the
# compiler's positions (runtime/census/census.h). make guard is the nightly
# part (coverage, the level milestone against the level campaign's tests of
# the tag check; the catalogue counted; the check), make guard-weekly the
# weekly part (the mutants and the catalogue's replays; the coverage of the
# campaign's other tests, of the tag nightly alone, reported apart, unless
# GUARD_COVERAGE_NIGHTLY=no, as CI's runs after the compiler changed on
# another day than Sunday; then the check). The guard makes what its tests
# need (Test.needs) before it runs them in its trees, which make nothing.
GUARD_VARIANTS := register gcbits cards escape stack stack-escape
guard_srcs_register := $(NEW_SRCS)
guard_srcs_gcbits := $(NEW_SRCS)
guard_srcs_cards := $(NEW_SRCS)
guard_srcs_escape := $(NEW_SRCS)
guard_srcs_stack := $(VM_SRCS)
guard_srcs_stack-escape := $(VM_SRCS)
guard_flags_register = -DRUNE_JIT=$(RUNE_JIT) $(GMP_FLAGS)
guard_flags_gcbits = $(guard_flags_register) -DRUNE_GC_BITS
guard_flags_cards = $(guard_flags_register) -DRUNE_BARRIER_CARDS
guard_flags_escape = $(guard_flags_register) -DLEN_ESCAPE=0x200000
guard_flags_stack :=
guard_flags_stack-escape := -DLEN_ESCAPE=0x200000
guard_libs_register = $(GMP_LDLIBS) $(VM_LIBS)
guard_libs_gcbits = $(guard_libs_register)
guard_libs_cards = $(guard_libs_register)
guard_libs_escape = $(guard_libs_register)
guard_libs_stack = $(VM_LIBS)
guard_libs_stack-escape = $(VM_LIBS)
define guard_variant
build/guard/$(1)/obj/%.o: %.c $$(VM_HDRS) $$(NEW_HDRS) $$(JIT_HDRS) build/foreign-selected build/gmp/selected | build/.doctor-vm
	@mkdir -p $$(dir $$@)
	$$(CC) $$(CFLAGS) --coverage -DRUNE_COV $$(guard_flags_$(1)) $$(RT_INC) $$(FFI_FLAGS) -c -o $$@ $$<
build/guard/$(1)/runevm: $$(patsubst %.c,build/guard/$(1)/obj/%.o,$$(guard_srcs_$(1)))
	$$(CC) $$(CFLAGS) --coverage -o $$@ $$^ $$(guard_libs_$(1))
endef
$(foreach v,$(GUARD_VARIANTS),$(eval $(call guard_variant,$(v))))
build/guard/pccov/runevm: build/foreign-selected $(NEW_SRCS) $(VM_HDRS) $(NEW_HDRS) $(JIT_HDRS) $(GMP_DIR)/config.mk build/gmp/selected | build/.doctor-vm
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -DRUNE_JIT=$(RUNE_JIT) -DRUNE_PCCOV $(RT_INC) $(GMP_FLAGS) $(FFI_FLAGS) -o $@ $(NEW_SRCS) $(GMP_LDLIBS) $(VM_LIBS)
guard-vms: $(foreach v,$(GUARD_VARIANTS),build/guard/$(v)/runevm) build/guard/pccov/runevm
guard: guard-vms bin/rune-test
	bin/rune-test guard coverage $(GUARD_FLAGS)
	bin/rune-test guard faults $(GUARD_FLAGS)
	bin/rune-test guard check $(GUARD_FLAGS)
GUARD_COVERAGE_NIGHTLY ?= yes
guard-weekly: guard-vms bin/rune-test
	bin/rune-test guard mutants $(GUARD_FLAGS)
	bin/rune-test guard faults --replay $(GUARD_FLAGS)
	$(if $(filter yes,$(GUARD_COVERAGE_NIGHTLY)),bin/rune-test guard coverage-nightly $(GUARD_FLAGS))
	bin/rune-test guard check $(GUARD_FLAGS)

# rhc's mutants (tests/runner/hsmutants.sml; docs/testing.md, rhc's mutants), each
# built into an rhc of its own and held to the jobs it names: minutes. HS_MUTANTS=HL01
# runs those alone. Their runs are in no level; the tag check prepares
# them (make check) and builds the first, a canary of the sources (the
# level campaign).
test-rhc-mutants: $(RUNE) vm bin/rune-test bin/rhc
	$(RUNE_TEST) --tier test-rhc-mutants

# 98 mode held (the haskell2010 roadmap's M3; tests/runner/hsstanding.sml;
# docs/testing.md, 98 mode held): this tree's rhc, or NEW's, against OLD's, each a
# tree or a commit, on tests/hs/lang, errors and accept, their views, D56's run set,
# the snapshot and the vendored files with pragmas; EXPECT names the moves the
# decided exceptions make. Not part of make check.
check-hs98: $(RUNE) vm bin/rune-test bin/rhc
	@test -n "$(OLD)" || { echo "usage: make check-hs98 OLD=TREE-OR-COMMIT [NEW=TREE-OR-COMMIT] [EXPECT=FILE]" >&2; exit 2; }
	RUNE_HS_OLD='$(OLD)' $(if $(NEW),RUNE_HS_NEW='$(NEW)') $(if $(EXPECT),RUNE_HS_EXPECT='$(EXPECT)') $(RUNE_TEST) --tier check-hs98

# 98 mode's manifest (tests/hs/manifest.tsv; docs/testing.md, 98 mode held): what this
# tree's rhc says of each item, its hashes, written again for a commit that moves one by a
# decision: the nightly shards, whose failures say what moved, then the join of their lines.
hs-manifest: bin/rune-test bin/rhc
	-RUNE_HS_STANDING_OUT=$(CURDIR)/tests/out/hs-manifest $(RUNE_TEST) 'hs-standing/manifest/*-of-*'
	RUNE_HS_STANDING_OUT=$(CURDIR)/tests/out/hs-manifest bin/rune-test hs-standing manifest-write

# Those of the cache alone (tests/runner/cachemutantlist.sml; docs/testing.md, The
# checks of the cache), each against the checks that must see it: minutes
test-cache-mutants: $(RUNE) vm basis-cache bin/rune-test bin/rune-incremental bin/rune-repl
	$(RUNE_TEST) --tier test-cache-mutants

MATRIX_SRCS := $(HOST_LAWS_SRCS) tests/runner/hostoutputs.sml tests/runner/matrixload.sml tests/runner/matrixprepare.sml \
               tests/runner/matrixsuite.sml tests/runner/matrixprogram.sml tests/runner/matrixperf.sml tests/runner/matrixexecutionfaults.sml tests/runner/matrixcachefaults.sml tests/runner/matrix.sml
MATRIX_DEPS := $(MATRIX_SRCS) tests/runner/matrix-main.sml
bin/rune-matrix.rbc: $(RUNE) $(MATRIX_DEPS) FORCE
	$(RUNE) --library test/runner --library binary --library digest --library test/unit $(MATRIX_SRCS) tests/runner/matrix-main.sml -o $@
# bin/rune-measure's wrapper depends on this one: the .rbc after |, as
# bin/rune-generate's wrapper takes its own (below).
bin/rune-matrix: $(RUNE) $(MATRIX_DEPS) bin/runevm Makefile bin/rune-generate bin/rune-inventory | bin/rune-matrix.rbc
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\n$(RHC_PIN)exec "$$d/runevm" "$$d/rune-matrix.rbc" "$$@"\n' > $@
	chmod +x $@

# Everything the tests of the tag check need: an alias, for one release, of what
# the runner makes now, each test naming the targets it needs (Test.needs;
# docs/testing.md, What a test needs made). The check-tools: lines beside the
# tools add theirs. No host's build: those are the hosts' suites'.
CHECK_TOOLS := vm boot runedoc basis-cache all repl dap kernel \
               bin/runelsp bin/rune-lsp-tests.rbc bin/rune-lsp-wire-tests.rbc bin/rune-lsp-documents-tests.rbc \
               bin/rune-lsp-workspace-tests.rbc bin/rune-lsp-controller-tests.rbc bin/rune-lsp-bench bin/rune-lsp-bench-tests.rbc \
               bin/rune-compiler-syntax-tests.rbc bin/rune-lsp-syntax-tests.rbc \
               bin/rune-compiler-analysis-tests.rbc bin/rune-lsp-oracle.rbc bin/rune-lsp-contexts.rbc bin/rune-lsp-replay.rbc \
               bin/rune-lsp-worker-wire-tests.rbc bin/rune-lsp-worker-process-tests.rbc bin/rune-lsp-worker-echo.rbc \
               bin/rune-lsp-worker-analysis-tests.rbc bin/rune-lsp-analysis-worker.rbc bin/rune-lsp-jobs-tests.rbc bin/rune-lsp-semantic-tests.rbc \
               bin/rune-compiler-state-audit bin/rune-compiler-state-model.rbc bin/rune-compiler-state-duplicate.rbc bin/rune-compiler-state-tests.rbc \
               bin/rune-compiler-witness-tests.rbc bin/rune-native-verify-tests.rbc bin/rune-compiler-store-tests.rbc bin/rune-migrate \
               bin/rune-boot bin/rune.rbc bin/rune.stack.rbc bin/runedoc.rbc bin/runedoc.stack.rbc \
               build/librune.a bin/runevm-gcbits bin/runevm-cards bin/runevm-escape bin/runevm-stack-escape \
               bin/runevm-census heapsim bin/runeisa.rbc build/bench-catalog.rbc \
               build/.doctor-check bin/rune-test build/basis-examples/.done build/laws/.done \
               $(if $(filter yes,$(NATIVE_HOST)),native-runtime build/.doctor-native)
check-tools: $(LOW_LEVEL_BINS) bin/runevm-jit bin/runevm-opt bin/rune-build bin/rune-build.rbc bin/rune-generate bin/rune-inventory bin/rune-measure $(CHECK_TOOLS) bin/runevm-sml build/intinf-alloc-test bin/rune-native-check bin/rune-heap-check bin/rune-laws-hosts bin/rune-doc-check bin/rune-matrix bin/rune-budget bin/rune-bench-check bin/rune-scenarios bin/rune-incremental bin/rune-functor-gen bin/rune-random bin/rune-external bin/rune-intinf bin/rune-windows bin/rune-suite bin/rune-protocol-check bin/rune-terminal bin/rune-ffi-check build/bench-counts.rbc

# The tier quick: tests/lang in its first way, the libraries, tests/doc and
# the canaries, under a minute (docs/testing.md, Tiers, profiles and what
# changed). The runner makes what else its tests run.
quick: $(RUNE) vm runedoc bin/rune-test | build/.doctor-check
	$(RUNE_TEST) --tier quick

# make check is the level milestone, what a milestone's commit runs, in
# about 15 minutes with the machine to itself; make check-campaign the level
# campaign, what a campaign's close and a pull request run (docs/testing.md,
# Levels). Each is make, then tests of the runner, which makes what its tests
# need first (each test names its targets) by the make that runs this one, as
# each of the steps that are makes of their own (named through a variable of
# its own, or make would take the runner for a make). The tests run at once
# where they share no files (tests/runner/main.sml), on the CPUs of the machine
# less its load from outside, or on JOBS when it is set.
CHECK_MAKE := $(MAKE)
check: all bin/rune-test | build/.doctor-check
	$(RUNE_TEST) --level milestone
.PHONY: check-campaign
check-campaign: all bin/rune-test | build/.doctor-check
	$(RUNE_TEST) --level campaign

# The caches compiles write (.rune; the frozen lib/cache stays until the next
# make basis-cache, docs/units.md), not those of the corpus trees or of other
# worktrees, which nothing here builds.
clean:
	rm -rf bin build build/doc-artifacts tests/out dist
	find . \( -path ./corpus -o -path ./.worktrees \) -prune -o \
	  -type d \( -name .cm -o -name MLB -o -name .rune -o -name .rhc -o -name .rprolog -o -name .rscheme -o -name .rlisp \) -prune -exec rm -rf {} +

.PHONY: test-intinf
test-intinf: $(RUNE) bin/runevm bin/runevm-stack bin/runevm-sml bin/rune-intinf bin/rune-test
	INTINF_RUNE=$(abspath $(RUNE)) $(RUNE_TEST) --tier test-intinf

# ---------------------------------------------------------------- install
# PREFIX defaults to /usr/local for root and ~/.local for anyone else;
# DESTDIR stages the tree elsewhere. `make install HOST=mlton` installs that
# host build instead of the bytecode compiler, with rune pointing at it.
# The target has no prerequisites: a root install builds nothing and fails if
# bin/ is empty, so `sudo make install` never leaves root-owned files behind.
PREFIX  ?=
DESTDIR ?=
HOST    ?=
INSTALL_FLAGS := $(if $(PREFIX),--prefix $(PREFIX)) $(if $(DESTDIR),--destdir $(DESTDIR)) $(if $(HOST),--host $(HOST))

install:
	@if [ "$$(id -u)" -eq 0 ]; then \
	  echo "install: running as root, installing what is in bin/ as it stands"; \
	else \
	  $(MAKE) --no-print-directory $(if $(HOST),vm $(HOST) boot bin/runedoc bin/runedoc.rbc bin/rune-build bin/rune-build.rbc $(if $(filter yes,$(NATIVE_HOST)),native-runtime),all repl bin/rune-build bin/rune-build.rbc); \
	fi
	RUNE_HEAP=$(RUNE_HEAP) SMLNJ=$(SMLNJ) sh scripts/install.sh $(INSTALL_FLAGS)

uninstall:
	sh scripts/install.sh --uninstall $(INSTALL_FLAGS)

# Distribution archives (docs/building.md, Distribution). The version is
# git's, the one runtime/version.h already carries. Phony: the archives
# land in the dist/ directory, whose stamp is not the archives'.
dist: dist-vscode bin/rune-build runtime/version.h bin/rune.rbc bin/rune-repl.img bin/runeffi.rbc bin/rhc.rbc bin/rhc.layer bin/rprolog.rbc bin/rprolog.support.layer/.done bin/rprolog.stdlib.layer/.done bin/rprolog.layer bin/rscheme.rbc bin/rscheme.support.layer/.done bin/rscheme.eval.layer/.done bin/rscheme.stdlib.layer/.done bin/rscheme.layer/.done bin/rlisp.rbc bin/rlisp.support.layer/.done bin/rlisp.eval.layer/.done bin/rlisp.stdlib.layer/.done bin/rlisp.layer/.done basis-cache \
      bin/dist/runevm bin/dist/runevm32 bin/dist/runevm-aarch64 bin/dist/runevm-ppc64 \
      bin/dist/runevm.exe bin/dist/runevm32.exe native-runtime-dist
	@mkdir -p dist
	bin/rune-build make-dist --out dist \
	  --version "$$(sed -n 's/^#define RUNE_VERSION "\(.*\)"$$/\1/p' runtime/version.h)" \
	  --lib lib --compiler bin/rune.rbc --repl bin/rune-repl.img \
	  --ffi bin/runeffi.rbc --ffi-assets ffi \
	  --rhc bin/rhc.rbc --rhc-share share/rhc --rhc-snapshot bin/rhc.layer \
	  --rprolog bin/rprolog.rbc --rprolog-share share/rprolog --rprolog-support bin/rprolog.support.layer --rprolog-stdlib bin/rprolog.stdlib.layer --rprolog-snapshot bin/rprolog.layer \
	  --rscheme bin/rscheme.rbc --rscheme-share share/rscheme --rscheme-support bin/rscheme.support.layer --rscheme-eval-support bin/rscheme.eval.layer --rscheme-stdlib bin/rscheme.stdlib.layer --rscheme-snapshot bin/rscheme.layer \
	  --rlisp bin/rlisp.rbc --rlisp-share share/rlisp --rlisp-support bin/rlisp.support.layer --rlisp-eval-support bin/rlisp.eval.layer --rlisp-stdlib bin/rlisp.stdlib.layer --rlisp-snapshot bin/rlisp.layer \
	  --cache lib/cache \
	  --linux x86_64=bin/dist/runevm --linux i686=bin/dist/runevm32 \
	  --linux aarch64=bin/dist/runevm-aarch64 --linux ppc64=bin/dist/runevm-ppc64 \
	  --windows x86_64=bin/dist/runevm.exe --windows i686=bin/dist/runevm32.exe \
	  $(foreach t,$(DIST_NATIVE),--native $(t)=$(DIST_EXE)/$(t)) \
	  --gmp-license '$(GMP_DIST_NATIVE_PREFIX)/share/licenses/gmp'

# The air-gap kit (docs/testing.md, The air-gap kit): the Linux x86-64 part of
# the archive above, with the stack VM and the case program compiled for both
# bytecodes and to a native executable, as dist/rune-big-VERSION.tar.gz. It needs only the
# x86-64 VMs, not dist's cross-builds; AIRGAP_VM=bin/dist/runevm takes dist's
# VM, with GMP linked in, and AIRGAP_RUNTIME=build/dist/x86_64-linux dist's
# runtime of rune --native. The kit's tool (tools/airgap/kit.sml) refuses a binary
# that needs a glibc newer than AIRGAP_GLIBC_MAX (RHEL 9's; runtime/sys/glibc_floor.h).
.PHONY: airgap-kit test-airgap-kit
AIRGAP_VM ?= bin/runevm
AIRGAP_VMSTACK ?= bin/runevm-stack
AIRGAP_RUNTIME ?= build
AIRGAP_GLIBC_MAX ?= 2.34
AIRGAP_VERSION = $$(sed -n 's/^\#define RUNE_VERSION "\(.*\)"$$/\1/p' runtime/version.h)
build/airgap/kit.rbc: tools/airgap/kit.sml $(RUNE)
	@mkdir -p build/airgap
	$(RUNE) --library collections --library io --library binary --library digest tools/airgap/kit.sml -o $@
build/airgap/big.rbc: tools/airgap/big.sml $(RUNE)
	@mkdir -p build/airgap
	$(RUNE) tools/airgap/big.sml -o $@
build/airgap/big-stack.rbc: tools/airgap/big.sml $(RUNE)
	@mkdir -p build/airgap
	$(RUNE) --target=stack tools/airgap/big.sml -o $@
build/airgap/big-native: tools/airgap/big.sml $(RUNE) build/librunevm.a build/native-link.txt
	$(RUNE) --native tools/airgap/big.sml -o $@
airgap-kit: $(AIRGAP_VM) $(AIRGAP_VMSTACK) bin/runevm bin/rune.rbc runtime/version.h build/airgap/kit.rbc build/airgap/big.rbc \
            build/airgap/big-stack.rbc build/airgap/big-native $(AIRGAP_RUNTIME)/librunevm.a $(AIRGAP_RUNTIME)/native-link.txt \
            tools/airgap/run.sh tools/airgap/README.md
	bin/runevm build/airgap/kit.rbc make --out dist --version "$(AIRGAP_VERSION)" \
	  --vm $(AIRGAP_VM) --vm-stack $(AIRGAP_VMSTACK) --compiler bin/rune.rbc --lib lib \
	  --rbc build/airgap/big.rbc --stack-rbc build/airgap/big-stack.rbc --native build/airgap/big-native \
	  --runtime $(AIRGAP_RUNTIME) \
	  --glibc-max $(AIRGAP_GLIBC_MAX) --source tools/airgap
# the kit made, then run here at 1/1024 of its sizes, its line held to tools/airgap/expected
test-airgap-kit: airgap-kit tools/airgap/expected
	bin/runevm build/airgap/kit.rbc test "dist/rune-big-$(AIRGAP_VERSION).tar.gz" tools/airgap/expected build/airgap/test

# Huge objects at the largest scale this machine holds (tests/big/check-big.sml; the
# lifting-limits roadmap's M5, M6; docs/testing.md, Huge objects): the kit's cases
# at the largest scale this machine holds (strings and byte arrays past 2^32, of the
# length escape), B01 on every engine, and the 32-bit VMs' longest object. Not part of make check: it wants CHECK_BIG_MEM_GB (16) GiB free and most
# of an hour. Every case runs alone under ulimit -v, --heap-limit and a timeout of
# its own (run.sh), not under the test runner, whose address space is too small.
.PHONY: check-big
CHECK_BIG_MEM_GB ?= 16
build/check-big.rbc: tests/big/check-big.sml $(RUNE)
	@mkdir -p build
	$(RUNE) tests/big/check-big.sml -o $@
check-big: airgap-kit build/check-big.rbc bin/runevm32 bin/runevm-stack32 $(RUNE) tests/big/longest32.sml
	bin/runevm build/check-big.rbc "dist/rune-big-$(AIRGAP_VERSION).tar.gz" build/check-big $(RUNE) $(CHECK_BIG_MEM_GB)

# VS Code uses copies of these runtimes, never a development/installed VM.
NODE ?= node
NPM ?= npm
VSIX_PUBLISHER ?= ruudkoot
VSCODE_CLIENT_SRCS := $(wildcard editors/vscode/src/*.js) editors/vscode/bundle.cjs
.PHONY: vscode dist-vscode test-vscode test-vscode-packaged test-vscode-editor
bin/rune-lsp-distribution-tests.rbc: $(RUNE) tests/lsp/client.sml tests/lsp/distribution-tests.sml FORCE
	$(RUNE) --library json --library lsp tests/lsp/client.sml tests/lsp/distribution-tests.sml -o $@
bin/rune-lsp-project-replay.rbc: $(RUNE) tests/lsp/client.sml tests/lsp/project-replay.sml FORCE
	$(RUNE) --library json --library lsp tests/lsp/client.sml tests/lsp/project-replay.sml -o $@
editors/vscode/node_modules/.package-lock.json: editors/vscode/package.json editors/vscode/package-lock.json
	$(NODE) -e 'if (+process.versions.node.split(".")[0] < 22) throw Error("VSIX tooling requires Node.js 22 or later")'
	cd editors/vscode && $(NPM) ci --ignore-scripts --no-audit --no-fund
build/vscode/client/.built: $(VSCODE_CLIENT_SRCS) editors/vscode/node_modules/.package-lock.json
	$(NODE) editors/vscode/bundle.cjs $(abspath build/vscode/client)
	touch $@
vscode dist-vscode: bin/rune-build bin/runelsp.rbc bin/dist/runevm bin/dist/runevm.exe build/vscode/client/.built
	bin/rune-build package-lsp --version "$$(sed -n 's/^#define RUNE_VERSION "\(.*\)"$$/\1/p' runtime/version.h)" \
	  --out build/vscode/extension --server bin/runelsp.rbc --lib lib \
	  --linux bin/dist/runevm --windows bin/dist/runevm.exe --publisher '$(VSIX_PUBLISHER)' \
	  --gmp-notices '$(GMP_DIST_NATIVE_PREFIX)/share/licenses/gmp' \
	  --node '$(NODE)' $(if $(filter dist-vscode,$@),--vsix dist)
test-vscode: bin/rune-build bin/rune-scenarios bin/rune-test
	$(RUNE_TEST) --tier test-vscode
test-vscode-packaged: dist-vscode bin/rune-lsp-distribution-tests.rbc bin/rune-scenarios
	VSIX_PUBLISHER='$(VSIX_PUBLISHER)' bin/rune-scenarios scenario-vscode-archive "$(abspath dist)/rune-language-server-$$(sed -n 's/^#define RUNE_VERSION "\(.*\)"$$/\1/p' runtime/version.h).vsix"
	build/vscode/extension/server/bin/runevm bin/rune-lsp-distribution-tests.rbc $(abspath build/vscode/extension)
test-vscode-editor: dist-vscode
	$(NODE) editors/vscode/test/editor.cjs "$(abspath dist)/rune-language-server-$$(sed -n 's/^#define RUNE_VERSION "\(.*\)"$$/\1/p' runtime/version.h).vsix"

# Portable suite correctness, serial measurements and deterministic counts
# (docs/plans/benchmarks.md). Timing thresholds stay outside make check.
BENCH_PROFILE ?= $(if $(filter bench bench-count bench-stats,$(MAKECMDGOALS)),normal,smoke)
# timed: `rune` is Rune as shipped (bin/rune-measure benchmarks); the stack
# VM is rune:stack
BENCH_TIMING_CONFIGS = rune,native:mlton,native:smlnj-legacy,native:polyml
BENCH_COUNT_CONFIGS = rune,rune:jit,rune:stack,rune:native
BENCH_CHECK_CONFIGS = rune,hosts
BENCH_CONFIGS ?= $(if $(filter bench-count bench-stats,$(MAKECMDGOALS)),$(BENCH_COUNT_CONFIGS),$(if $(filter bench,$(MAKECMDGOALS)),$(BENCH_TIMING_CONFIGS),$(BENCH_CHECK_CONFIGS)))
BENCH_FILTER ?=
.PHONY: bench-check bench-check-all bench-smoke bench bench-count bench-stats
build/bench-catalog.rbc: examples/benchmarks/shared/catalog.sml examples/benchmarks/shared/catalog-main.sml $(RUNE)
	$(RUNE_STACK) --lint examples/benchmarks/shared/catalog.sml examples/benchmarks/shared/catalog-main.sml -o $@

build/bench-coverage.rbc: examples/benchmarks/shared/catalog.sml examples/benchmarks/shared/coverage.sml examples/benchmarks/shared/coverage-main.sml $(RUNE)
	$(RUNE) --lint examples/benchmarks/shared/catalog.sml examples/benchmarks/shared/coverage.sml examples/benchmarks/shared/coverage-main.sml -o $@

.PHONY: bench-coverage
bench-coverage: bin/rune-test
	$(RUNE_TEST) --tier bench-coverage

bench-check: build/bench-catalog.rbc vm bin/rune-test bin/rune-bench-check
	bin/runevm-stack build/bench-catalog.rbc --check
	BENCH_PROFILE=$(BENCH_PROFILE) BENCH_CONFIGS=$(BENCH_CONFIGS) BENCH_FILTER='$(BENCH_FILTER)' bin/rune-bench-check catalogue

# Bounded correctness/metadata only; wall-clock thresholds stay outside check.
bench-smoke: build/bench-catalog.rbc build/bench-report.rbc build/bench-counts.rbc build/bench-coverage.rbc vm bin/rune-test bin/rune-bench-check bin/rune-measure
	bin/runevm build/bench-coverage.rbc --check
	$(RUNE_TEST) --tier bench-smoke

# Every imported program has a smoke and normal profile. This explicit target
# covers the complete catalogue; request extra hosts/engines through filters.
bench-check-all: build/bench-catalog.rbc vm bin/rune-test bin/rune-bench-check
	bin/runevm-stack build/bench-catalog.rbc --check
	bin/rune-bench-check catalogue --profile smoke --configs '$(BENCH_CONFIGS)' --filter '$(BENCH_FILTER)'
	bin/rune-bench-check catalogue --profile normal --configs '$(BENCH_CONFIGS)' --filter '$(BENCH_FILTER)'

build/bench-report.rbc: examples/benchmarks/shared/catalog.sml examples/benchmarks/shared/report.sml examples/benchmarks/shared/report-main.sml $(RUNE)
	$(RUNE_STACK) --lint examples/benchmarks/shared/catalog.sml examples/benchmarks/shared/report.sml examples/benchmarks/shared/report-main.sml -o $@

build/bench-counts.rbc: examples/benchmarks/shared/catalog.sml examples/benchmarks/shared/counts.sml examples/benchmarks/shared/counts-main.sml $(RUNE)
	$(RUNE_STACK) --lint examples/benchmarks/shared/catalog.sml examples/benchmarks/shared/counts.sml examples/benchmarks/shared/counts-main.sml -o $@

bench bench-count bench-stats: bin/rune-measure build/bench-catalog.rbc build/bench-report.rbc build/bench-counts.rbc vm
	bin/runevm-stack build/bench-catalog.rbc --check
	BENCH_PROFILE=$(BENCH_PROFILE) BENCH_CONFIGS=$(BENCH_CONFIGS) BENCH_FILTER='$(BENCH_FILTER)' BENCH_LEVEL=$(BENCH_LEVEL) BENCH_MODE=$(BENCH_MODE) BENCH_SAMPLES=$(BENCH_SAMPLES) BENCH_REPETITIONS=$(BENCH_REPETITIONS) bin/rune-measure benchmarks $(if $(filter bench-count,$@),count,$(if $(filter bench-stats,$@),stats,time))

.PHONY: test-intinf-backends
test-intinf-backends: $(RUNE) bin/runevm bin/runevm-sml bin/rune-intinf bin/rune-test
	INTINF_RUNE=$(abspath $(RUNE)) $(RUNE_TEST) --tier test-intinf-backends

build/intinf-alloc-test: tests/intinf/alloc-failure.c runtime/intinf.c $(filter-out runtime/copies.c,$(COPIES_SRCS)) build/librune.a $(RT_HDRS) $(GMP_DIR)/config.mk build/gmp/selected
	$(CC) $(CFLAGS) $(RT_INC) $(GMP_FLAGS) -o $@ tests/intinf/alloc-failure.c $(filter-out runtime/copies.c,$(COPIES_SRCS)) build/librune.a $(GMP_LDLIBS) $(VM_LIBS)

.PHONY: test-intinf-hardening
test-intinf-hardening: $(RUNE) vm bin/runevm-sml build/intinf-alloc-test bin/rune-intinf bin/rune-test
	INTINF_RUNE=$(abspath $(RUNE)) NATIVE_HOST=$(NATIVE_HOST) $(RUNE_TEST) --tier test-intinf-hardening


.PHONY: test-intinf-cross
test-intinf-cross: bin/rune-intinf
	bin/rune-intinf prepare-cross --jobs $(JOBS) --prefix '$(if $(GMP_PREFIX),$(GMP_PREFIX),build/deps/gmp/native)'
	bin/rune-intinf dependency --require-all
	bin/rune-intinf cross --sml-vms tests/out/intinf/cross-builds/sml-vms

.PHONY: test-intinf-dependency
test-intinf-dependency: bin/rune-intinf bin/rune-test
	$(RUNE_TEST) --tier test-intinf-dependency

# SML benchmark/scenario workers. Entry scripts only locate their payloads.
BUDGET_SRCS := tests/runner/sh.sml tests/runner/children.sml examples/benchmarks/shared/catalog.sml tests/runner/budgets.sml tests/runner/budgets-main.sml
bin/rune-budget.rbc: $(RUNE) $(BUDGET_SRCS) FORCE
	$(RUNE) --library test/runner --library test/unit $(BUDGET_SRCS) -o $@
BENCH_CHECK_SRCS := $(HOST_LAWS_SRCS) tests/runner/hostoutputs.sml tests/runner/matrixload.sml tests/runner/matrixprepare.sml tests/runner/matrixsuite.sml tests/runner/matrixprogram.sml \
                    examples/benchmarks/shared/catalog.sml tests/runner/budgets.sml tests/runner/budgetfaults.sml tests/runner/benchcases.sml tests/runner/benchchecks.sml \
                    tests/runner/benchmarkrun.sml tests/runner/benchmarkextras.sml tests/runner/benchmarkfaults.sml tests/runner/benchmarkmeasurement.sml \
                    tests/runner/inventorytests.sml tests/runner/benchmarks.sml tests/runner/benchmarks-main.sml
bin/rune-bench-check.rbc: $(RUNE) $(BENCH_CHECK_SRCS) tests/runner/benchmark-cases.json tests/runner/inventory-cases.json FORCE
	$(RUNE) --library test/runner --library json --library binary --library digest --library test/unit $(BENCH_CHECK_SRCS) -o $@
SCENARIO_SRCS := tests/runner/sh.sml tests/runner/hosts.sml tests/runner/children.sml tests/runner/scenarios.sml tests/runner/windowsdir.sml tests/runner/installchecks.sml \
                 tests/runner/binaryfixtures.sml tests/runner/archivecheck.sml tests/runner/distchecks.sml tests/runner/vscodechecks.sml tests/runner/scenariojobs.sml tests/runner/scenarios-main.sml
bin/rune-scenarios.rbc: $(RUNE) $(SCENARIO_SRCS) FORCE
	$(RUNE) --library test/runner --library json --library test/unit $(SCENARIO_SRCS) -o $@
bin/rune-budget bin/rune-bench-check bin/rune-scenarios: bin/%: bin/%.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\n$(RHC_PIN)exec "$$d/runevm" "$$d/$(notdir $@).rbc" "$$@"\n' > $@
	chmod +x $@

# Incremental edits, cache corruption and externally provisioned corpora.
INCREMENTAL_BASE_SRCS := tests/runner/sh.sml tests/runner/hosts.sml tests/runner/children.sml tests/runner/scenarios.sml \
                         tests/runner/cacheplant.sml tests/runner/incrementalfixtures.sml tests/runner/incremental.sml
INCREMENTAL_SRCS := $(INCREMENTAL_BASE_SRCS) tests/runner/cachefacts.sml tests/runner/cacheflags.sml tests/runner/cachechecks.sml tests/runner/warmchecks.sml tests/runner/storechecks.sml tests/runner/incrementalextra.sml tests/runner/smlscan.sml \
                    tests/runner/mutationproject.sml tests/runner/mutationchecks.sml tests/runner/mutationhistory.sml \
                    tests/runner/mltonincremental.sml tests/runner/incrementalfaults.sml tests/runner/soundness.sml \
                    tests/runner/layerchecks.sml tests/runner/incremental-main.sml
bin/rune-incremental.rbc: $(RUNE) $(INCREMENTAL_SRCS) tests/runner/incremental-edits-v1.json FORCE
	$(RUNE) --library test/runner --library json --library random $(INCREMENTAL_SRCS) -o $@
bin/rune-incremental: bin/rune-incremental.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-incremental.rbc" "$$@"\n' > $@
	chmod +x $@
.PHONY: test-bio test-nlp
test-bio: $(RUNE) $(RUNEDOC) vm FORCE bin/rune-test
	$(RUNE_TEST) 'lib/bio/*' 'lib/bio/io/*' 'lib/bio/plot/*' 'lib/bio/graph/*' 'lib/bio/relation/*' 'lib/examples/bio/*'
test-nlp: $(RUNE) $(RUNEDOC) vm FORCE bin/rune-test
	$(RUNE_TEST) 'lib/nlp/*' 'lib/nlp/tokenizers/*' 'lib/nlp/morph/*' 'lib/nlp/speech/*' 'lib/nlp/draw/*' 'lib/nlp/relation/*' 'lib/examples/nlp/*'

EXTERNAL_SRCS := $(INCREMENTAL_BASE_SRCS) tests/runner/externalchecks.sml tests/runner/mltonmade.sml tests/runner/confharness_sig.sml tests/runner/confharness.sml tests/runner/xmlconf.sml tests/runner/xincludeconf.sml tests/runner/xsdconf.sml tests/runner/qt3conf.sml tests/runner/xqutsconf.sml tests/runner/xqfttsconf.sml tests/runner/xslt30conf.sml tests/runner/xproc30conf.sml tests/runner/svgconf.sml tests/runner/pngconf.sml tests/runner/jpegconf.sml tests/runner/iccconf.sml tests/runner/tiffconf.sml tests/runner/otfconf.sml tests/runner/pdfconf.sml tests/runner/fontconf.sml tests/runner/drawconf.sml tests/runner/plotconf.sml tests/runner/calendarconf.sml tests/runner/financeconf.sml tests/runner/logicconf.sml tests/runner/realinfconf.sml tests/runner/pariconf.sml tests/runner/magmaconf.sml tests/runner/nagconf.sml tests/runner/ortoolsconf.sml tests/runner/tensorconf.sml tests/runner/sparseconf.sml tests/runner/fftconf.sml tests/runner/nnconf.sml tests/runner/mlconf.sml tests/runner/plconf.sml tests/runner/sqliteconf.sml tests/runner/relconf.sml tests/runner/cubeconf.sml tests/runner/scmconf.sml tests/runner/clconf.sml tests/runner/yamlconf.sml tests/runner/tomlconf.sml tests/runner/mdconf.sml tests/runner/jsonconf.sml tests/runner/asn1conf.sml tests/runner/iniconf.sml tests/runner/sgmlconf.sml tests/runner/idnaconf.sml tests/runner/zipconf.sml tests/runner/arjconf.sml tests/runner/lhaconf.sml tests/runner/sevenzipconf.sml tests/runner/tarconf.sml tests/runner/ooxmlconf.sml tests/runner/rngconf.sml tests/runner/odfconf.sml tests/runner/pkiconf.sml tests/runner/tlsconf.sml tests/runner/quicconf.sml tests/runner/httpconf.sml tests/runner/mathmlconf.sml tests/runner/rdfconf.sml tests/runner/midiconf.sml tests/runner/wavconf.sml tests/runner/flacconf.sml tests/runner/binfmtconf.sml tests/runner/html5libconf.sml tests/runner/graphconf.sml tests/runner/graphvizconf.sml tests/runner/astroconf.sml tests/runner/bioconf.sml tests/runner/chemconf.sml tests/runner/gisconf.sml tests/runner/statsconf.sml tests/runner/nlpconf.sml tests/runner/meshconf.sml tests/runner/unitsconf.sml tests/runner/external-main.sml
# bin/rune with a limit to its heap, which is else twice what lives, more than
# 9 GB here: in 6 GB the collections take some 5% of the compile's time more
bin/rune-external.rbc: $(RUNE) $(EXTERNAL_SRCS) FORCE
	bin/runevm --heap-size $(RUNE_HEAP) --heap-limit 6000000000 bin/rune.rbc --lib bin/../lib --library test/runner --library json --library json/path --library test/unit --library collections --library binary --library source --library io --library unicode --library random --library digest --library checksum --library crypto --library encoding --library idna --library uri --library entities --library pretty --library pretty/repl --library xml --library regex --library xinclude --library xdm --library xpath --library xsd --library relaxng --library xquery --library xslt --library xproc --library compress --library archive --library zip --library arj --library lha --library 7z --library tar --library color --library geom2d --library geom3d --library math/float --library stats/core --library css --library icc --library exif --library image --library png --library jpeg --library tiff --library opentype --library font --library draw --library svg --library svg/draw --library pdf --library pdf/draw --library pdf/xmp --library calendar --library viz --library plot --library calendar/plot --library finance --library rational --library bdd --library simplex --library fd --library math/algebra --library math/data --library logic/sat --library logic --library math/realinf --library math/nt --library math/poly --library math/padic --library math/linalg --library math/group --library math/nf --library math/ncalg --library math/rep --library math/lie --library math/commalg --library math/funfield --library math/topology --library math/polytope --library math/scheme --library math/csa --library math/curve --library math/modform --library math/lfun --library math/comb --library math/code --library math/interp --library math/diffeq --library math/pde --library math/opt --library math/opt/io --library math/cpsat --library math/cpsat/io --library math/routing --library math/routing/io --library math/combopt --library math/combopt/io --library compat/pari --library compat/pari/plot --library compat/magma/group --library compat/magma/alg --library compat/magma/rep --library compat/magma/lie --library compat/magma/commalg --library compat/magma/fields --library compat/magma/geom --library compat/magma/arith --library compat/magma/discrete --library compat/magma --library compat/nag/base --library compat/nag/core --library compat/nag/linalg --library compat/nag/sparsefft --library compat/nag/interp --library compat/nag/diffeq --library compat/nag/pde --library compat/nag/opt --library compat/nag/stats --library compat/nag/finance --library compat/nag --library compat/ortools/base --library compat/ortools/lp --library compat/ortools/sat --library compat/ortools/flatzinc --library compat/ortools/mathopt --library compat/ortools/routing --library compat/ortools/combopt --library compat/ortools --library tensor --library tensor/io --library tensor/realinf --library sparse/exact --library sparse --library sparse/io --library sparse/plot --library autograd --library fft --library fft/autograd --library fft/plot --library nn --library nn/onnx --library nn/llm --library nn/whisper --library ml --library ml/io --library ml/relation --library ml/plot --library stats/multivar --library stats --library stats/relation --library stats/io --library stats/plot --library graph --library graph/exact --library graph/sparse --library dot --library dot/graph --library graphviz --library dot/viz --library graphio --library graphio/viz --library sqlite --library csv --library relation --library cube --library yaml --library toml --library markdown --library markdown/frontmatter --library asn1 --library asn1/xer --library asn1/jer --library ini --library sgml --library net/addr --library net --library net/sim --library pki --library tls --library quic --library http --library xmldsig --library formula --library opc --library ooxml --library odf/package --library odf --library mathml --library mathml/draw --library mathml/eval --library rdf --library rdf/http --library rdf/sqlite --library riff --library ogg --library midi --library midi/net --library audio --library wav --library flac --library binfmt --library binfmt/obj --library astro --library astro/io --library astro/ephem --library astro/healpix --library astro/plot --library astro/relation --library bio --library bio/io --library bio/relation --library html --library chem --library chem/io --library chem/draw --library gis --library gis/io --library gis/sqlite --library gis/raster --library gis/viz --library gis/geoip --library gis/network --library gis/network/io --library nlp --library nlp/tokenizers --library nlp/morph --library nlp/speech --library nlp/draw --library nlp/relation --library mesh --library mesh/csg --library mesh/geom --library mesh/io --library mesh/draw --library units --library units/tensor --library units/realinf --library units/relation --library units/plot $(EXTERNAL_SRCS) -o $@
bin/rune-external: bin/rune-external.rbc bin/runevm Makefile bin/rune-generate bin/rune-inventory
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-external.rbc" "$$@"\n' > $@
	chmod +x $@

CONF_TARGETS := xmlconf xinclude xsdtests qt3 xquts xqftts xslt30 xproc30 \
                svgconf pngconf jpegconf iccconf tiffconf otfconf pdfconf \
                fontconf drawconf plotconf graphconf graphvizconf calendarconf \
                financeconf logicconf realinfconf pariconf magmaconf nagconf ortoolsconf tensorconf sparseconf \
                fftconf nnconf mlconf plconf sqliteconf relconf cubeconf \
                scmconf clconf yamlconf tomlconf mdconf jsonconf asn1conf \
                iniconf sgmlconf idnaconf zipconf arjconf lhaconf sevenzipconf \
                tarconf ooxmlconf rngconf odfconf pkiconf tlsconf quicconf \
                httpconf mathmlconf rdfconf midiconf wavconf flacconf html5lib \
                binfmtconf astroconf bioconf chemconf gisconf statsconf nlpconf \
                meshconf unitsconf
.PHONY: $(CONF_TARGETS) test-stats test-chemconf test-unitsconf
$(CONF_TARGETS): bin/rune-external
	bin/rune-external $@
test-stats: $(RUNE) $(RUNEDOC) vm FORCE bin/rune-test
	$(RUNE_TEST) 'lib/stats/core/*' 'lib/stats/*' 'lib/stats/relation/*' 'lib/stats/io/*' 'lib/stats/plot/*' 'lib/examples/stats/*'
test-chemconf: chemconf
test-unitsconf: unitsconf

# Generated programs of functors, each compiled with functors as functions
# and as copies, whole and in units (docs/testing.md, Generated functor
# programs).
FUNCTOR_GEN_SRCS := tests/runner/sh.sml tests/runner/functorgen.sml tests/runner/functorgen-main.sml
bin/rune-functor-gen.rbc: $(RUNE) $(FUNCTOR_GEN_SRCS) FORCE
	$(RUNE) --library test/runner --library test/property $(FUNCTOR_GEN_SRCS) -o $@
bin/rune-functor-gen: bin/rune-functor-gen.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-functor-gen.rbc" "$$@"\n' > $@
	chmod +x $@

# Random programs, natively and as bytecode (docs/testing.md, Random programs).
RANDOM_SRCS := tests/runner/sh.sml tests/runner/nativeleft.sml tests/runner/randomsml.sml tests/runner/randomcut.sml tests/runner/randomrun.sml tests/runner/random-main.sml
bin/rune-random.rbc: $(RUNE) $(RANDOM_SRCS) FORCE
	$(RUNE) --library test/runner --library test/property $(RANDOM_SRCS) -o $@
bin/rune-random: bin/rune-random.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-random.rbc" "$$@"\n' > $@
	chmod +x $@

INTINF_SRCS := $(INCREMENTAL_BASE_SRCS) tests/runner/bytecode.sml tests/runner/commandwords.sml \
               tests/runner/intinfchecks.sml tests/runner/measured.sml tests/runner/intinfmeasurements.sml \
               tests/runner/intinfbackends.sml tests/runner/intinfhardening.sml tests/runner/intinfstorage.sml \
               tests/runner/windowsdir.sml tests/runner/gmpchecks.sml tests/runner/gmpdownloadchecks.sml tests/runner/gmpinstallchecks.sml tests/runner/gmpplatformchecks.sml tests/runner/intinffaults.sml tests/runner/intinffixtures.sml tests/runner/intinf-main.sml
bin/rune-intinf.rbc: $(RUNE) $(INTINF_SRCS) $(wildcard tests/intinf/fixtures/*) FORCE
	$(RUNE) --library test/runner --library json --library binary --library digest $(INTINF_SRCS) -o $@
bin/rune-intinf: bin/rune-intinf.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-intinf.rbc" "$$@"\n' > $@
	chmod +x $@

FFI_CHECK_SRCS := tests/runner/sh.sml tests/runner/children.sml tests/ffi/check.sml
bin/rune-ffi-check.rbc: $(RUNE) $(FFI_CHECK_SRCS) FORCE
	$(RUNE) --library test/runner --library json --library binary --library digest $(FFI_CHECK_SRCS) -o $@
bin/rune-ffi-check: bin/rune-ffi-check.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-ffi-check.rbc" "$$@"\n' > $@
	chmod +x $@
bin/rune-cfrontend.rbc: $(RUNE) tools/cfrontend/main.sml $(wildcard lib/language/c/*.sml) FORCE
	$(RUNE) --library json --library language/c tools/cfrontend/main.sml -o $@
bin/rune-cfrontend: bin/rune-cfrontend.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" "$$d/rune-cfrontend.rbc" "$$@"\n' > $@
	chmod +x $@
bin/rune-ffi-model.rbc: $(RUNE) tools/ffimodel/main.sml $(wildcard lib/ffi/model/*.sml) FORCE
	$(RUNE) --library json --library language/c --library ffi/model tools/ffimodel/main.sml -o $@
bin/rune-ffi-model: bin/rune-ffi-model.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nexec "$$d/runevm" "$$d/rune-ffi-model.rbc" "$$@"\n' > $@
	chmod +x $@

FFI_MODEL_CHECK_SRCS := tests/runner/sh.sml tests/runner/hosts.sml tests/runner/children.sml tests/ffi/model-check.sml
check-tools: bin/rune-ffi-model bin/rune-ffi-model-check
bin/rune-ffi-model-check.rbc: $(RUNE) $(FFI_MODEL_CHECK_SRCS) FORCE
	$(RUNE) --library test/runner --library json $(FFI_MODEL_CHECK_SRCS) -o $@
bin/rune-ffi-model-check: bin/rune-ffi-model-check.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-ffi-model-check.rbc" "$$@"\n' > $@
	chmod +x $@
.PHONY: test-ffi-model test-ffi-model-windows test-ffi-model-hosts
test-ffi-model: $(RUNE) vm bin/rune-ffi-model bin/rune-ffi-model-check bin/rune-test
	$(RUNE_TEST) --tier test-ffi-model
test-ffi-model-windows: $(RUNE) vm bin/rune-ffi-model bin/rune-ffi-model-check bin/rune-test bin/rune-windows
	$(RUNE_TEST) --tier test-ffi-model-windows
test-ffi-model-hosts: $(RUNE) vm bin/rune-ffi-model-check bin/rune-test bin/rune-generate
	$(RUNE_TEST) --tier test-ffi-model-hosts

FFI_SHIM_CHECK_SRCS := tests/runner/sh.sml tests/runner/hosts.sml tests/runner/children.sml tests/ffi/shim-check.sml
check-tools: bin/rune-ffi-shim-check
bin/rune-ffi-shim-check.rbc: $(RUNE) $(FFI_SHIM_CHECK_SRCS) FORCE
	$(RUNE) --library test/runner $(FFI_SHIM_CHECK_SRCS) -o $@
bin/rune-ffi-shim-check: bin/rune-ffi-shim-check.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-ffi-shim-check.rbc" "$$@"\n' > $@
	chmod +x $@
.PHONY: test-ffi-shims test-ffi-shims-hosts
test-ffi-shims: $(RUNE) vm windows bin/rune-ffi-shim-check bin/rune-test bin/rune-windows
	$(RUNE_TEST) --tier test-ffi-shims
test-ffi-shims-hosts: $(RUNE) vm bin/rune-ffi-shim-check bin/rune-test
	$(RUNE_TEST) --tier test-ffi-shims-hosts

C_LAYOUT_CHECK_SRCS := tests/runner/sh.sml tests/runner/children.sml tests/ffi/layout-check.sml
check-tools: bin/rune-c-layout-check
bin/rune-c-layout-check.rbc: $(RUNE) $(C_LAYOUT_CHECK_SRCS) $(wildcard lib/language/c/*.sml) FORCE
	$(RUNE) --library test/runner --library language/c $(C_LAYOUT_CHECK_SRCS) -o $@
bin/rune-c-layout-check: bin/rune-c-layout-check.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-c-layout-check.rbc" "$$@"\n' > $@
	chmod +x $@
.PHONY: test-c-layout
test-c-layout: $(RUNE) vm bin/rune-c-layout-check bin/rune-test
	$(RUNE_TEST) --tier test-c-layout

HEADER_LAYOUT_CHECK_SRCS := tests/runner/sh.sml tests/runner/hosts.sml tests/runner/children.sml tests/ffi/header-layout-check.sml
check-tools: bin/rune-header-layout-check
bin/rune-header-layout-probe.rbc: $(RUNE) tests/ffi/header-layout.sml $(wildcard lib/ffi/model/*.sml) $(wildcard lib/language/c/*.sml) FORCE
	$(RUNE) --library json --library language/c --library ffi/model tests/ffi/header-layout.sml -o $@
bin/rune-real32-probe.rbc: $(RUNE) tests/ffi/real32.sml $(wildcard lib/ffi/marshal/*.sml) FORCE
	$(RUNE) --library ffi/marshal tests/ffi/real32.sml -o $@
bin/rune-header-layout-check.rbc: $(RUNE) $(HEADER_LAYOUT_CHECK_SRCS) FORCE
	$(RUNE) --library test/runner --library ffi/model $(HEADER_LAYOUT_CHECK_SRCS) -o $@
bin/rune-header-layout-check: bin/rune-header-layout-check.rbc bin/rune-header-layout-probe.rbc bin/rune-real32-probe.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-header-layout-check.rbc" "$$@"\n' > $@
	chmod +x $@
.PHONY: test-ffi-header-layout test-ffi-real32
test-ffi-header-layout: $(RUNE) vm bin/rune-header-layout-check bin/rune-test bin/rune-windows
	$(RUNE_TEST) --tier test-ffi-header-layout
test-ffi-real32: $(RUNE) vm bin/rune-header-layout-check bin/rune-test
	$(RUNE_TEST) --tier test-ffi-real32

C_FRONTEND_CHECK_SRCS := tests/runner/sh.sml tests/runner/hosts.sml tests/runner/children.sml tests/ffi/frontend-check.sml
check-tools: bin/rune-c-check
bin/rune-c-check.rbc: $(RUNE) $(C_FRONTEND_CHECK_SRCS) $(wildcard lib/language/c/*.sml) FORCE
	$(RUNE) --library test/runner --library json --library language/c $(C_FRONTEND_CHECK_SRCS) -o $@
bin/rune-c-check: bin/rune-c-check.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-c-check.rbc" "$$@"\n' > $@
	chmod +x $@
.PHONY: test-c-frontend test-c-frontend-windows
test-c-frontend: $(RUNE) vm bin/rune-c-check bin/rune-test
	$(RUNE_TEST) --tier test-c-frontend
test-c-frontend-windows: $(RUNE) vm bin/rune-c-check bin/rune-test
	$(RUNE_TEST) --tier test-c-frontend-windows
.PHONY: test-ffi-contracts test-ffi-windows test-ffi-libffi
test-ffi-contracts: $(RUNE) vm bin/rune-ffi-check bin/rune-test
	$(RUNE_TEST) --tier test-ffi-contracts
test-ffi-windows: $(RUNE) vm bin/rune-ffi-check bin/rune-test bin/rune-windows
	$(RUNE_TEST) --tier test-ffi-windows
test-ffi-libffi: $(RUNE) vm bin/rune-ffi-check bin/rune-test
	$(RUNE_TEST) --tier test-ffi-libffi

.PHONY: test-ffi-runtime test-ffi-runtime-asan test-ffi-runtime-windows
test-ffi-runtime: $(RUNE) vm bin/rune-ffi-check bin/rune-test
	$(RUNE_TEST) --tier test-ffi-runtime
test-ffi-runtime-asan: $(RUNE) vm vm-asan bin/rune-ffi-check bin/rune-test
	$(RUNE_TEST) --tier test-ffi-runtime-asan
test-ffi-runtime-windows: $(RUNE) vm windows bin/rune-ffi-check bin/rune-test bin/rune-windows
	$(RUNE_TEST) --tier test-ffi-runtime-windows

WINDOWS_SRCS := $(HOST_LAWS_SRCS) tests/runner/langchecks.sml tests/runner/bytecode.sml \
                tests/runner/matrixload.sml tests/runner/vmchecks.sml tests/runner/vmoracles.sml \
                tests/runner/topology.sml tests/runner/windowschecks.sml tests/runner/platformfaults.sml tests/runner/windowsjobs.sml tests/runner/windows-main.sml
bin/rune-windows.rbc: $(RUNE) $(WINDOWS_SRCS) FORCE
	$(RUNE) --library test/runner --library binary --library digest --library test/unit $(WINDOWS_SRCS) -o $@
bin/rune-suite.rbc: $(RUNE) tests/runner/sh.sml tests/runner/suite-main.sml FORCE
	$(RUNE) --library test/runner tests/runner/sh.sml tests/runner/suite-main.sml -o $@
bin/rune-windows: bin/rune-windows.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\n$(RHC_PIN)exec "$$d/runevm" "$$d/rune-windows.rbc" "$$@"\n' > $@
	chmod +x $@
bin/rune-suite: bin/rune-suite.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\n$(RHC_PIN)exec "$$d/runevm" "$$d/rune-suite.rbc" "$$@"\n' > $@
	chmod +x $@

PROTOCOL_SRCS := tests/runner/sh.sml tests/runner/hosts.sml tests/runner/children.sml tests/runner/windowsdir.sml \
                 tests/runner/protocolio.sml tests/runner/protocoljson.sml tests/runner/replprotocolchecks.sml \
                 tests/runner/dapchecks.sml tests/runner/kernelchecks.sml tests/runner/protocolchecks.sml tests/runner/protocolfaults.sml tests/runner/protocol-main.sml
bin/rune-protocol-check.rbc: $(RUNE) $(PROTOCOL_SRCS) FORCE
	$(RUNE) --allow-prim --library test/runner --library jupyter --library dap --library unicode --library jsonrpc --library json --library zmtp $(PROTOCOL_SRCS) -o $@
bin/rune-protocol-check: bin/rune-protocol-check.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-protocol-check.rbc" "$$@"\n' > $@
	chmod +x $@

TERMINAL_SRCS := tests/runner/sh.sml tests/runner/hosts.sml tests/runner/children.sml tests/runner/commandwords.sml tests/runner/windowsdir.sml \
                 tests/runner/terminalpattern.sml tests/runner/terminalio.sml tests/runner/terminalchecks.sml tests/runner/terminalraw.sml \
                 tests/runner/terminaldisplay.sml tests/runner/terminalplatform.sml tests/runner/terminalfaults.sml tests/runner/terminalraces.sml tests/runner/terminal-main.sml
# the terminal's emulator beside the runner
bin/rune-terminal.rbc: $(RUNE) $(TERMINAL_SRCS) FORCE
	$(RUNE) --library terminal --library unicode --library test/runner \
	  $(TERMINAL_SRCS) -o $@
bin/rune-terminal: bin/rune-terminal.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\n$(RHC_PIN)exec "$$d/runevm" "$$d/rune-terminal.rbc" "$$@"\n' > $@
	chmod +x $@

# Development measurements and captured-report readers (P2.14).
MEASURE_SRCS := tests/runner/sh.sml tests/runner/children.sml tests/runner/commandwords.sml \
                tests/runner/terminalpattern.sml examples/benchmarks/shared/catalog.sml tools/measure/common.sml \
                tools/measure/basics.sml tools/measure/group-rules.sml tools/measure/profile.sml tools/measure/mmu.sml \
                tools/measure/mmu-cli.sml tools/measure/format.sml tools/measure/score-text.sml \
                tools/measure/gc-score.sml tools/measure/census.sml tools/measure/gc-eval.sml tools/measure/jit-dump.sml \
                tools/measure/perf-repl.sml tools/measure/hol.sml tools/measure/lex-corpus.sml \
                tools/measure/gc-tables.sml tools/measure/check-old.sml tools/measure/timeline-data.sml \
                tools/measure/timeline.sml tools/measure/pause-text.sml tools/measure/pauses.sml \
                tools/measure/sim-sweeps.sml tools/measure/sim-validate.sml tools/measure/tabular.sml \
                tools/measure/layout-text.sml tools/measure/layout-tables.sml tools/measure/validation-text.sml \
                tools/measure/sim-report3.sml tools/measure/sim-report-data.sml tools/measure/sim-report2.sml \
                tools/measure/sim-report1-data.sml tools/measure/sim-report1.sml tools/measure/gc-report-data.sml \
                tools/measure/gc-report.sml tools/measure/gc-measure.sml tools/measure/benchmarks.sml \
                tools/measure/layout-measure.sml tools/measure/quiet.sml tools/measure/standing-gate.sml \
                tools/measure/operations.sml tools/measure/ceiling.sml tools/measure/suspensions.sml \
                tools/measure/gc-roadmap.sml tools/measure/gc-probe.sml \
                tools/measure/perf-units.sml tools/measure/perf-cycles.sml tools/measure/intinf-common.sml \
                tools/measure/intinf-compare.sml tools/measure/intinf-dispatch.sml tools/measure/intinf-conversion.sml \
                tools/measure/intinf-design.sml tools/measure/main.sml
bin/rune-measure.rbc: $(RUNE) $(MEASURE_SRCS) $(wildcard tools/measure/fixtures/*) FORCE
	$(RUNE) --library collections --library io --library unicode --library test/runner --library json --library binary --library digest $(MEASURE_SRCS) -o $@
bin/rune-measure: bin/rune-measure.rbc bin/runevm Makefile bin/rune-generate bin/rune-inventory bin/rune-matrix build/bench-report.rbc build/bench-counts.rbc
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-measure.rbc" "$$@"\n' > $@
	chmod +x $@

# Post-bootstrap generators (P2.15); pre-host build-list/version adapters stay independent.
GENERATE_SRCS := tests/runner/sh.sml tests/runner/children.sml tests/runner/commandwords.sml \
                 tests/runner/terminalpattern.sml tests/runner/smlscan.sml tools/measure/common.sml \
                 tools/generate/text.sml tools/generate/perf.sml tools/generate/adt.sml tools/generate/fxp.sml tools/generate/fixtures.sml \
                 tools/generate/annotations.sml tools/generate/host-basis.sml tools/generate/mlb.sml \
                 tools/generate/flatten.sml tools/generate/toposort.sml tools/generate/signatures.sml \
                 tools/generate/unicode-base.sml tools/generate/unicode-normal.sml tools/generate/unicode-render.sml \
                 tools/generate/unicode-profile.sml tools/generate/unicode-security.sml tools/generate/unicode.sml \
                 tools/generate/unicode-idna.sml \
                 tools/generate/rewrites.sml tools/generate/rewrite-poly.sml tools/generate/rewrite-nj.sml \
                 tools/generate/mlton-prims.sml tools/generate/xc2.sml tools/generate/xc2-poly.sml \
                 tools/generate/xc2-nj.sml tools/generate/structures.sml tools/generate/inventory-base.sml \
                 tools/generate/inventory-discover.sml tools/generate/inventory-classify.sml \
                 tools/generate/inventory-credits.sml tools/generate/inventory-build.sml tools/generate/inventory.sml \
                 tools/generate/hs2010.sml tools/generate/main.sml
GENERATE_DEPS := $(GENERATE_SRCS) $(wildcard tools/generate/data/*)
bin/rune-generate.rbc: $(RUNE) $(GENERATE_DEPS) FORCE
	$(RUNE) --library collections --library io --library test/runner --library json --library binary --library digest --library unicode $(GENERATE_SRCS) -o $@
# Other programs' wrappers depend on these two, so they take the .rbc after
# | and depend on what it is made from instead: make rewrites a FORCE'd .rbc
# at every make that reaches it, and a wrapper written after it each time
# would put every program that depends on the wrapper out of date (make
# bin/rune-test, then bin/rune-doc-check and bin/rune-matrix stale to
# bin/rune-test --no-build, which asks make with FORCE taken as old). They
# are written again when the generator's sources, $(RUNE), the VM or the
# Makefile change. bin/rune-matrix's wrapper does the same.
bin/rune-generate bin/rune-inventory: $(RUNE) $(GENERATE_DEPS) bin/runevm Makefile | bin/rune-generate.rbc
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-generate.rbc" $(if $(filter bin/rune-inventory,$@),inventory )"$$@"\n' > $@
	chmod +x $@

# Portable relinking controller: post-bootstrap only, never a GMP/VM prerequisite.
BUILDER_RUNE_SRCS := tools/builder/io.sig tools/builder/rune-io.sml $(BUILDER_MODEL_SRCS) tools/builder/main.sml tools/builder/run.sml
bin/rune-build.rbc: $(RUNE) $(BUILDER_RUNE_SRCS) FORCE
	$(RUNE) --library collections --library io --library json --library binary --library digest --library unicode --library checksum $(BUILDER_RUNE_SRCS) -o $@
bin/rune-build-rune: bin/rune-build.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_BUILD_ROOT:-}" ]; then RUNE_BUILD_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_BUILD_ROOT; fi\nexec "$$d/runevm" "$$d/rune-build.rbc" "$$@"\n' > $@
	chmod +x $@


SDL_CHECK_SRCS := tests/runner/sh.sml tests/runner/children.sml tests/runner/exampleprojects.sml tests/ffi/sdl/check.sml
check-tools: bin/rune-sdl-check
bin/rune-sdl-check.rbc: $(RUNE) $(SDL_CHECK_SRCS) FORCE
	$(RUNE) --library test/runner --library json $(SDL_CHECK_SRCS) -o $@
bin/rune-sdl-check: bin/rune-sdl-check.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-sdl-check.rbc" "$$@"\n' > $@
	chmod +x $@
.PHONY: test-sdl test-sdl-gui test-sdl-windows test-sdl-asan
test-sdl: $(RUNE) vm bin/runeffi bin/rune-sdl-check bin/rune-test
	$(RUNE_TEST) --tier test-sdl
test-sdl-gui: $(RUNE) vm bin/runeffi bin/rune-sdl-check bin/rune-test
	$(RUNE_TEST) --tier test-sdl-gui
test-sdl-windows: $(RUNE) vm windows bin/runeffi bin/rune-sdl-check bin/rune-test bin/rune-windows
	$(RUNE_TEST) --tier test-sdl-windows
test-sdl-asan: $(RUNE) vm-asan bin/runeffi bin/rune-sdl-check bin/rune-test
	$(RUNE_TEST) --tier test-sdl-asan

.PHONY: test-win32-sdl-driver test-win32-sdl-driver-gui
test-win32-sdl-driver: $(RUNE) vm bin/runeffi bin/rune-sdl-check bin/rune-test
	$(RUNE_TEST) --tier test-win32-sdl-driver
test-win32-sdl-driver-gui: $(RUNE) vm bin/runeffi bin/rune-sdl-check bin/rune-test
	$(RUNE_TEST) --tier test-win32-sdl-driver-gui

.PHONY: test-win32-sdl-contract test-win32-sdl-contract-gui test-win32-app-sdl test-win32-app-sdl-gui
test-win32-sdl-contract: $(RUNE) vm bin/runeffi bin/rune-sdl-check bin/rune-test
	$(RUNE_TEST) --tier test-win32-sdl-contract
test-win32-sdl-contract-gui: $(RUNE) vm bin/runeffi bin/rune-sdl-check bin/rune-test
	$(RUNE_TEST) --tier test-win32-sdl-contract-gui
test-win32-app-sdl: $(RUNE) vm bin/runeffi bin/rune-sdl-check bin/rune-test
	$(RUNE_TEST) --tier test-win32-app-sdl
test-win32-app-sdl-gui: $(RUNE) vm bin/runeffi bin/rune-sdl-check bin/rune-test
	$(RUNE_TEST) --tier test-win32-app-sdl-gui

# Optional FFI dependencies are provisioned explicitly, before VM/binding builds.
# Original source manifests are committed under ffi/{libffi,sdl}/source.json.
FFI_DEPS_OPTIONS ?=
.PHONY: ffi-libffi ffi-sdl ffi-libffi-windows32 ffi-libffi-windows64 ffi-sdl-windows32 ffi-sdl-windows64
ffi-libffi: bin/rune-build
	bin/rune-build build-ffi libffi --jobs $(JOBS) $(FFI_DEPS_OPTIONS)
ffi-sdl: bin/rune-build
	bin/rune-build build-ffi sdl --jobs $(JOBS) $(FFI_DEPS_OPTIONS)
ffi-libffi-windows32: bin/rune-build
	bin/rune-build build-ffi libffi --target windows32 --jobs $(JOBS) $(FFI_DEPS_OPTIONS)
ffi-libffi-windows64: bin/rune-build
	bin/rune-build build-ffi libffi --target windows64 --jobs $(JOBS) $(FFI_DEPS_OPTIONS)
ffi-sdl-windows32: bin/rune-build
	bin/rune-build build-ffi sdl --target windows32 --jobs $(JOBS) $(FFI_DEPS_OPTIONS)
ffi-sdl-windows64: bin/rune-build
	bin/rune-build build-ffi sdl --target windows64 --jobs $(JOBS) $(FFI_DEPS_OPTIONS)

FFI_DEPS_MODEL_SRCS := tools/builder/io.sig tools/builder/rune-io.sml tools/builder/common.sml tools/builder/options.sml \
                       tools/builder/archive.sml tools/builder/ffi-deps.sml tests/ffi/provision/model.sml
check-tools: bin/rune-ffi-deps-check
bin/rune-ffi-deps-check.rbc: $(RUNE) $(FFI_DEPS_MODEL_SRCS) FORCE
	$(RUNE) --library collections --library io --library unicode --library json --library binary --library digest --library checksum $(FFI_DEPS_MODEL_SRCS) -o $@
bin/rune-ffi-deps-check: bin/rune-ffi-deps-check.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_BUILD_ROOT:-}" ]; then RUNE_BUILD_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_BUILD_ROOT; fi\nexec "$$d/runevm" "$$d/rune-ffi-deps-check.rbc" "$$@"\n' > $@
	chmod +x $@
.PHONY: test-ffi-deps
test-ffi-deps: $(RUNE) vm bin/rune-ffi-deps-check bin/rune-test
	$(RUNE_TEST) --tier test-ffi-deps
# Original SDK generation and native Windows GUI acceptance; .build files
# contain source/virtual-module declarations only.
WIN32_NATIVE_CHECK_SRCS := tests/runner/sh.sml tests/runner/children.sml tests/runner/exampleprojects.sml tests/ffi/win32/native/check.sml
bin/rune-win32-check.rbc: $(RUNE) $(WIN32_NATIVE_CHECK_SRCS) FORCE
	$(RUNE) --library test/runner --library json $(WIN32_NATIVE_CHECK_SRCS) -o $@
bin/rune-win32-check: bin/rune-win32-check.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-win32-check.rbc" "$$@"\n' > $@
	chmod +x $@
check-tools: bin/rune-win32-check
.PHONY: win32-generated check-win32-generated
win32-generated: $(RUNE) bin/runeffi bin/rune-win32-check
	bin/rune-win32-check generate
check-win32-generated: $(RUNE) bin/runeffi bin/rune-win32-check
	bin/rune-win32-check check
.PHONY: test-win32-native test-win32-app-native
test-win32-native: $(RUNE) vm windows bin/runeffi bin/rune-win32-check bin/rune-test bin/rune-windows
	$(RUNE_TEST) --tier test-win32-native
test-win32-app-native: $(RUNE) vm windows bin/runeffi bin/rune-win32-check bin/rune-test bin/rune-windows
	$(RUNE_TEST) --tier test-win32-app-native

# Each planted defect must compile, then fail its intended shared WIN32 check.
WIN32_MUTANT_SRCS := tests/runner/sh.sml tests/runner/children.sml tests/ffi/win32/mutants.sml
.PHONY: test-win32-contract-mutants
bin/rune-win32-mutants.rbc: $(RUNE) $(WIN32_MUTANT_SRCS) tests/ffi/win32/contract.sml FORCE
	$(RUNE) --library test/runner --library json --library binary --library digest $(WIN32_MUTANT_SRCS) -o $@
test-win32-contract-mutants: $(RUNE) vm bin/rune-win32-mutants.rbc
	bin/runevm bin/rune-win32-mutants.rbc

SDL_REPL_CHECK_SRCS := tests/runner/sh.sml tests/runner/children.sml tools/lsp/seconds.sml tests/ffi/sdl/repl-check.sml
bin/rune-sdl-repl-check.rbc: $(RUNE) $(SDL_REPL_CHECK_SRCS) tests/ffi/sdl/repl-session.sml FORCE
	$(RUNE) --library test/runner --library json --library binary --library digest $(SDL_REPL_CHECK_SRCS) -o $@

FFI_REPL_CHECK_SRCS := tests/runner/sh.sml tests/runner/children.sml tools/lsp/seconds.sml tests/ffi/generator/repl-check.sml
.PHONY: test-ffi-repl
bin/rune-ffi-repl-check.rbc: $(RUNE) $(FFI_REPL_CHECK_SRCS) tests/ffi/generator/repl-session.sml FORCE
	$(RUNE) --library test/runner --library json --library binary --library digest $(FFI_REPL_CHECK_SRCS) -o $@
test-ffi-repl: $(RUNE) vm bin/runeffi.rbc bin/rune-repl.img bin/rune-ffi-repl-check.rbc
	bin/runevm bin/rune-ffi-repl-check.rbc

.PHONY: ffi-libffi-linux32 ffi-libffi-aarch64 ffi-libffi-ppc64 test-ffi-portability
ffi-libffi-linux32: bin/rune-build
	bin/rune-build build-ffi libffi --target linux32 --prefix '$(FFI_LINUX32_PREFIX)' --jobs $(JOBS) $(FFI_DEPS_OPTIONS)
ffi-libffi-aarch64: bin/rune-build
	bin/rune-build build-ffi libffi --target aarch64 --prefix '$(FFI_AARCH64_PREFIX)' --jobs $(JOBS) $(FFI_DEPS_OPTIONS)
ffi-libffi-ppc64: bin/rune-build
	bin/rune-build build-ffi libffi --target ppc64 --prefix '$(FFI_PPC64_PREFIX)' --jobs $(JOBS) $(FFI_DEPS_OPTIONS)

FFI_CROSS_CHECK_SRCS := tests/runner/sh.sml tests/runner/children.sml tests/ffi/cross-check.sml
check-tools: bin/rune-ffi-cross-check
bin/rune-ffi-cross-check.rbc: $(RUNE) $(FFI_CROSS_CHECK_SRCS) FORCE
	$(RUNE) --library test/runner --library json --library binary --library digest $(FFI_CROSS_CHECK_SRCS) -o $@
bin/rune-ffi-cross-check: bin/rune-ffi-cross-check.rbc bin/runevm Makefile
	printf '#!/bin/sh\nd=$$(dirname "$$0")\nif [ -z "$${RUNE_TEST_ROOT:-}" ]; then RUNE_TEST_ROOT=$$(CDPATH= cd "$$d/.." && pwd); export RUNE_TEST_ROOT; fi\nexec "$$d/runevm" "$$d/rune-ffi-cross-check.rbc" "$$@"\n' > $@
	chmod +x $@
test-ffi-portability: $(RUNE) bin/runeffi vm ffi-portability bin/rune-ffi-cross-check bin/rune-test
	$(RUNE_TEST) --tier test-ffi-portability

.PHONY: test-sdl-hosts test-win32-hosts
test-sdl-hosts: host-builds bin/rune-boot bin/runeffi bin/rune-sdl-check bin/rune-test
	$(RUNE_TEST) --tier test-sdl-hosts
test-win32-hosts: host-builds bin/rune-boot bin/runeffi bin/rune-win32-check bin/rune-test
	$(RUNE_TEST) --tier test-win32-hosts

SDL_GENERATED_SRCS := tests/runner/sh.sml tests/runner/children.sml tests/ffi/sdl/generated.sml
.PHONY: sdl-generated check-sdl-generated
bin/rune-sdl-generated.rbc: $(RUNE) $(SDL_GENERATED_SRCS) FORCE
	$(RUNE) --library test/runner --library json --library binary --library digest $(SDL_GENERATED_SRCS) -o $@
sdl-generated: $(RUNE) vm bin/runeffi bin/rune-sdl-generated.rbc
	bin/runevm bin/rune-sdl-generated.rbc generate
check-sdl-generated: $(RUNE) vm bin/runeffi bin/rune-sdl-generated.rbc
	bin/runevm bin/rune-sdl-generated.rbc check
