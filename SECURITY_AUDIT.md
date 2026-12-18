# Security Audit: Rattle (anthropics/rattle, initial release, Dec 17, 2026)

Fork audit by creaturemonster, Dec 18, 2026. Scope: every vulnerability *documented by upstream* in `rattle/docs/THREAT_MODEL.md`, `rattle/docs/THREAT_MODEL_DETAILS.md`, `antt/README.md`, `antt/docs/overview.md`, and `antt/docs/soundness-record.md`. Upstream states this list is not exhaustive: "there may be more" and "since every search has found something, you should expect more."
Status in this branch: **Patched** = a verifiable change is in this branch. **Mitigation** = a guardrail/workflow change, not a code fix. **Open** = documented, not patched here; most need a toolchain redesign or a full bootstrap (4-6 h, 32 GiB RAM, up to 100 GB disk) to test.

## A. Soundness of the proof checker (AnTT)

A1. **Stale cache accepts false statements.** AnTT has accepted false statements from stale checked files, e.g. after an allowed axiom changed. Cache rows in the soundness record: 21 false statements via cache mixes, races over a warm cache, checksum collisions, and stale facade axiom lists. Status: **Mitigation** - `security/check-verdict-of-record.sh` forces a fresh, empty, absolute `ANTT_CACHE_DIR` outside the source tree for any verdict of record, per upstream's own guidance.

A2. **Eight known open classes in AnTT's soundness record** (E291, C116, C93, E280, E273, C104, C117, C125): deep/symlinked files not seen by a check; what AnTT fills in beneath an allowed axiom differing between runs; changed axioms passing the link via steps not rerun; names/operators/fixities read otherwise than the rules say in or beneath an axiom's statement; plugin fallback axioms reading differently between runs; axioms passed on whole by a module not being listed. Status: **Open** (upstream-known).

A3. **Interface files can prove false together** unless `--recheck-links` is on; that option still does not see every step not rerun, and does not bind `antt type`/`nf`/`print`. Status: **Mitigation** - the verdict-of-record script always passes `--recheck-links` and rechecks named theorems with the slow kernel (`antt-core --show`).

A4. **New kernel wrong yeses (fixed upstream, listed for the record).** J2-J5: closed proofs of false, incl. two 32-bit overflows (bytecode compiler list cut to 32 bits; loader operand count cut to 32 bits). Guards are new and, per upstream, no person has read the kernel line by line. Old kernel K1-K4 similar. Status: **Open** (trust issue).

A5. **Editing during a build.** Saving a file while it is verified can give a verdict for its earlier text; checksums can be made to collide. Status: **Mitigation** - the script hashes all sources before and after the check and refuses the verdict if anything changed.

A6. **Host/build trust.** A check does not defend against hostile build files or forged caches; do not share AnTT/Bazel caches with untrusted people or jobs. Control characters in folder names can hide/forge lines in axiom listings. Status: **Open** (operational).

## B. Rattle compiler and language

B1. **Front end is trusted and silently miscompiles.** Proofs are about MIR; the source language has no formal semantics. Dozens of documented front-end bugs silently run other code than expected (method lookup, derives, coercions, closures, macros, named impls, function pointers, `Future::poll` on `Box<F>`, etc.; full list in THREAT_MODEL_DETAILS.md, "Known bugs in the front end"). Status: **Open**.

B2. **Safe code can corrupt memory in an unproved build.** Unchecked `requires` and trait laws, `'static` closures/impl Trait that borrow, lifetime loss in associated types, self-referential `Copy`/`Send` bounds, pinned-field moves in the dialect, const-block layout errors. `rattle build --unproved` and `proved = False` give no guarantees at all, even for safe code. Status: **Open** (by design; never deploy unproved builds).

B3. **Unsafe code use-after-free the compiler misses.** Raw pointers to fields of a moved `Box`/array element, pointers to constants, `&mut` redirected through raw pointers (many enumerated forms), match guards writing through raw pointers. Status: **Open**.

B4. **Contracts that mislead.** ~50 documented ways a contract reads true and means less: pattern names binding variables (`Some LIMIT` matches any `Some`), suffixed/signed/quoted literals binding variables, `.new` on references making contracts empty, equality seeing nothing inside cells/locks/atomics, `specs/Allows.antt` entries not limiting `main`/`async`, existential over a struct ignoring its invariant, etc. Compiler accepts each with no warning. Status: **Open**.

B5. **Library theorems can be empty or false.** False contracts via `dyn` ghost members, shared contracts across all `dyn`s/function pointers of a type, bounds the logic does not meet (Send/Sync/Unpin), `may_dangle` drops in handwritten proofs, unproved/extern modules assumed valid. Only a whole-program verdict checks these. Status: **Open**.

B6. **Foreign code (FFI).** Each foreign contract becomes an axiom; one false axiom voids every guarantee including memory safety. No layout checking behind raw pointers, no theorem covers the linked executable, libc/linker/loader all trusted. Status: **Open** (design).

B7. **Axioms in proofs.** Excluded middle / choice consistency with AnTT is expected but not proved. Custom axioms whose parts AnTT infers can change meaning with build order and were used to verify a false contract. Status: **Open**.

## C. Guarantees that do not exist even when verified

C1. Stack/heap/thread exhaustion: a verified program can abort at any call from stack overflow and still satisfy its contract; no way to state or prove stack requirements. C2. No timing, memory-use, leak, or side-channel guarantees; old memory contents can leak through pipes, `poll`/`select`, `getdents` padding. C3. IO contracts describe system calls, not what ends up on disk; core dumps can write files. C4. Linker output has no RELRO. C5. Setuid callers can lower stack limits and close fds 0-2, redirecting output into privileged files.

## D. The machine model

D1. x86/Linux model is tested, not proved to match real hardware; assumes x86-64-v3, Linux 6.18 behavior, no debugger, no other process touching memory, no `/proc` self-memory access, fds 0-2 open, no seccomp interference. Model is known to miss some rare executions; covers only certain Intel/AMD families, excludes SEV/TDX VMs, FRED, processor tracing. Nothing checks any of this at run time. Status: **Open** (assumption, disclosed).

D2. The final `rattle` executable is not verified: it statically links unverified AnTT and musl, and is built without checking proofs. Bootstrapping trusts AnTT (unverified), which trusts the Rust toolchain. Status: **Open** (disclosed).

## Patches in this branch

1. `SECURITY_AUDIT.md` (this file): the catalog above.
2. `security/check-verdict-of-record.sh`: enforces upstream's verdict-of-record procedure (fresh empty cache outside the source tree, `--recheck-links`, source-tree hash before/after to detect edits during the check, slow-kernel recheck of named theorems with `antt-core --show`). Tested with stub `antt`/`antt-core` binaries: passes a clean run, refuses a run whose sources change mid-check (exit 1), and refuses a missing source dir (exit 2).

Everything marked Open above remains open. Do not use Rattle or AnTT for production or for verifying untrusted code, per upstream's own warning.
