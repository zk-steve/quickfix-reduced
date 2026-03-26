# QuickFIX FIX.4.4 Rust Migration Tracker

## Purpose

Track the focused migration of the QuickFIX C++ socket acceptor and socket initiator paths to Rust.

This tracker is intentionally narrower than a full QuickFIX rewrite:

- Target protocol: `FIX.4.4` only.
- Transport scope: TCP socket acceptor and initiator only.
- Validation scope: no dictionary-driven validation.
- Priorities: session consistency first, then performance.

## Current Status

- Planning completed.
- Initial Rust wire crate created at `rust/quickfix-fix44`.
- The first implementation slice is intentionally isolated from the existing Autotools/CMake build.
- Implemented:
  - streaming FIX frame extraction
  - `BodyLength` and `CheckSum` validation
  - required session-header decoding
  - typed admin decoding for core session messages
  - admin/session message encoding
  - in-memory session core with:
    - initiator and acceptor logon paths
    - heartbeat and test-request timers
    - logout handling
    - resend request generation
    - gap-fill sequence resets
    - out-of-order queue processing
  - async initiator transport with:
    - reconnect scheduling
    - host rotation and priority start-over behavior
    - TCP socket option application
    - local-server integration coverage
  - async acceptor transport with:
    - per-port listeners
    - lazy session lookup from the first inbound logon
    - allowed-remote-address enforcement after session resolution
    - support for multiple configured sessions on the same accept port
  - unified transport shutdown based on `CancellationToken`
  - QuickFIX-style config parsing with:
    - repeated `[SESSION]` sections
    - `[DEFAULT]` merging even when defaults appear later in the file
    - case-insensitive key lookup
    - optional environment-variable expansion
    - FIX.4.4-only validation
    - typed initiator and acceptor transport config builders
  - file-backed store with:
    - QuickFIX-compatible `.body`, `.header`, `.seqnums`, and `.session` files
    - persisted sender and target sequence numbers
    - persisted outbound messages and range reload
    - session creation time persistence
    - reset and refresh behavior
  - file-backed logs with:
    - QuickFIX-compatible `messages.current.log` and `event.current.log` files
    - numbered backup rotation
    - clear and append behavior
  - runtime wiring for persisted sessions with:
    - unified `CancellationToken` shutdown across initiator and acceptor tasks
    - session actors seeded from persisted sender and target sequence numbers
    - outbound FIX frames persisted by actual header `MsgSeqNum`
    - transport-level incoming, outgoing, and event logging
  - top-level bootstrap with:
    - launch from parsed `QuickFixSettings`, raw config strings, or config files
    - optional env-var expansion during config-file startup
    - acceptor-first startup ordering before initiators are spawned
    - unified engine handle with clean shutdown across all launched transports
    - unified cross-transport event fan-in while preserving per-handle subscriptions
  - persisted resend replay with:
    - application-message retransmit from the file store
    - gap-fill sequence resets for admin-only ranges
    - resend-time `PossDupFlag` and `OrigSendingTime` rewriting
  - session validation coverage for:
    - `CheckLatency` and `MaxLatency`
    - `SendingTime` accuracy enforcement after logon
    - hard disconnect on pre-logon `BeginString` and `CompID` mismatches
    - `PossDupFlag` handling for low-sequence duplicates
    - `OrigSendingTime` required-tag validation on resent non-`SequenceReset` messages
    - `OrigSendingTime > SendingTime` rejection with logout
  - parity-style regression coverage for:
    - initiator reconnect after remote disconnect
    - initiator sender and target seqnum recovery from the file store across process restart
    - acceptor sender and target seqnum recovery from the file store across process restart
    - acceptor `ResetOnDisconnect` sequence reset across reconnects
    - resend-request gap-fill behavior when `PersistMessages=N`
  - parity fixture runner with:
    - support for existing multi-connection server-side `.def` fixtures through QuickFIX-style connection ids
    - QuickFIX-style `<TIME>` and `<FILE:...>` fixture expansion
    - Ruby-harness-compatible connection-id parsing, so commas inside FIX text fields are preserved
    - persistent frame decoding across socket reads, so burst resend responses are compared correctly
    - field masking using `test/definitions/fields.fmt`
    - direct execution against either an external endpoint or the Rust FIX.4.4 acceptor
  - external C++ parity batch with:
    - curated FIX.4.4 session fixture list in `rust/quickfix-fix44/fixtures/fix44-session-fixtures.txt`
    - batch runner script in `rust/quickfix-fix44/scripts/run-cpp-fix44-parity.sh`
    - successful run against the existing C++ acceptor: 36 fixtures passed, 0 failed
    - includes duplicate-session coverage such as `1b_DuplicateIdentity.def` and `AlreadyLoggedOn.def`
    - includes first-message validation fixtures such as `1c_InvalidSenderCompID.def`, `1c_InvalidTargetCompID.def`, `1d_InvalidLogonWrongBeginString.def`, and `1e_NotLogonMessage.def`
    - includes latency and resend validation fixtures such as `1d_InvalidLogonBadSendingTime.def`, `2o_SendingTimeValueOutOfRange.def`, `2f_PossDupOrigSendingTimeTooHigh.def`, and `2g_PossDupNoOrigSendingTime.def`
    - includes post-logon validation and control-flow fixtures such as `2e_PossDupAlreadyReceived.def`, `2e_PossDupNotReceived.def`, `2i_BeginStringValueUnexpected.def`, `7_ReceiveRejectMessage.def`, and `13b_UnsolicitedLogoutMessage.def`
  - Rust-acceptor parity coverage for focused FIX.4.4 session fixtures:
    - `1b_DuplicateIdentity.def`
    - `AlreadyLoggedOn.def`
    - `1e_NotLogonMessage.def`
    - `1d_InvalidLogonBadSendingTime.def`
    - `2e_PossDupAlreadyReceived.def`
    - `2e_PossDupNotReceived.def`
    - `2i_BeginStringValueUnexpected.def`
    - `2o_SendingTimeValueOutOfRange.def`
    - `7_ReceiveRejectMessage.def`
    - `13b_UnsolicitedLogoutMessage.def`
  - session-level regression coverage for resend validation without requiring an application echo path:
    - pre-logon `BeginString` mismatch disconnects without a session-level `Logout`
    - pre-logon `CompID` mismatch disconnects without a session-level `Logout`
    - low-sequence `PossDupFlag=Y` duplicates missing `OrigSendingTime`
    - low-sequence `PossDupFlag=Y` duplicates with `OrigSendingTime > SendingTime`
  - benchmark harness with:
    - Criterion bench target at `rust/quickfix-fix44/benches/fix44_core.rs`
    - wire decode benchmarks for single-frame and burst heartbeat parsing
    - session-state benchmarks for steady-state logged-on heartbeat processing, high-sequence resend-request generation, and low-sequence `PossDupFlag=Y` duplicate handling
    - config parsing benchmark for a representative single-session QuickFIX config
    - local short-run baseline from `cargo bench --bench fix44_core -- --warm-up-time 0.1 --measurement-time 0.2 --sample-size 10`:
      - `wire_decode/single_logon`: about `244 ns`
      - `wire_decode/heartbeat_burst/256`: about `41.0 us`
      - `session_inbound/logged_on_heartbeat_kind_check`: about `2.12 us`
      - `session_inbound/high_seq_heartbeat_resend_request`: about `2.29 us`
      - `session_inbound/low_seq_possdup_duplicate`: about `3.20 us`
      - `config_parse/single_session`: about `11.3 us`
  - unit tests for fragmentation, checksum recovery, encoder round trips, session-state transitions, host selection, transport behavior, config parsing, file-store persistence, file-log behavior, bootstrap launch/shutdown, and persisted resend replay
- Existing C++ code remains the behavioral reference.

Current limits of the Rust session core:

- client-side `eCONNECT` fixture flows are still pending
- the Rust parity harness still has no generic application callback path, so application-echo fixtures remain covered by the external C++ batch and direct session/runtime tests rather than full Rust-acceptor fixture runs
- the Rust parity harness derives session identity from the fixture profile, so invalid first-logon `CompID` cases and non-`FIX.4.4` first-message fixtures stay in the external batch rather than direct `rust-acceptor` runs

## Source-of-Truth C++ Areas

Use these files to confirm parity requirements before changing design assumptions:

- `src/C++/SocketInitiator.cpp`
- `src/C++/SocketAcceptor.cpp`
- `src/C++/SocketConnection.cpp`
- `src/C++/Session.cpp`
- `src/C++/SessionState.h`
- `src/C++/SessionFactory.cpp`
- `src/C++/SessionSettings.cpp`
- `src/C++/Settings.cpp`
- `src/C++/FileStore.cpp`
- `src/C++/FileLog.cpp`
- `src/C++/HostDetailsProvider.cpp`
- `src/C++/Parser.cpp`

## Scope Decisions

### Keep

- Session logon and logout flow.
- Heartbeat and test-request timers.
- Sender and target sequence number tracking.
- Resend request and sequence reset handling.
- Out-of-order queueing and replay behavior.
- Acceptor lazy session binding from the first inbound message.
- Initiator reconnect loop and failover host rotation.
- QuickFIX-style config format with `[DEFAULT]` and repeated `[SESSION]`.
- File-backed message store and file-backed logs.
- Core session checks:
  - `BeginString`
  - `BodyLength`
  - `CheckSum`
  - `MsgSeqNum`
  - `SenderCompID`
  - `TargetCompID`
  - `SendingTime`
  - `PossDupFlag`
  - `OrigSendingTime`

### Drop

- FIX.4.0, FIX.4.1, FIX.4.2, FIX.4.3, FIXT.1.1, FIX.5.0, FIX.5.0SP1, FIX.5.0SP2.
- XML data dictionary loading and validation.
- Generated typed message coverage for the full protocol.
- SSL transports.
- Threaded socket variants.
- Python, Ruby, SWIG, and other language binding concerns.
- Database stores and database logs.
- HTTP acceptor support.

## Recommended Rust Architecture

### High-Level Design

- Use an actor-style design with one owned state machine per FIX session.
- Keep transport, parsing, session state, config, store, and logging as separate modules.
- Avoid a one-to-one C++ class port. Preserve behavior, not inheritance shape.

### Core Modules

- `config`
  - Parse QuickFIX config files.
  - Merge `[DEFAULT]` into repeated `[SESSION]` blocks.
  - Enforce `FIX.4.4`-only scope.
- `wire`
  - Incremental FIX frame parser.
  - Encoder for admin/session messages.
  - Minimal field extraction for app messages.
- `session`
  - Session state machine.
  - Timers, seqnums, resend, gap fill, logon/logout.
- `transport`
  - Initiator connection manager.
  - Acceptor listener and connection dispatcher.
- `store`
  - File-backed seqnum and message persistence.
- `log`
  - Event and message logs.
- `app`
  - Application callback interface for `on_create`, `on_logon`, `on_logout`, `to_admin`, `from_admin`, `to_app`, `from_app`.

### Recommended Crates

- `tokio` for async sockets and timers.
- `socket2` for TCP socket options.
- `bytes` for buffer ownership and reuse.
- `memchr` for fast SOH scanning.
- `time` for timestamps and session windows.
- `winnow` for QuickFIX config parsing.
- `tracing` for structured logs.
- `smallvec` or `arrayvec` only if profiling shows allocation pressure in the hot path.

## Key Behavioral Notes to Preserve

### Initiator

- Drive reconnect attempts from a timer loop.
- Support per-session `ReconnectInterval`.
- Support numbered host failover keys:
  - `SocketConnectHost`
  - `SocketConnectPort`
  - `SocketConnectHost1`
  - `SocketConnectPort1`
  - and so on
- Support `HostSelectionPolicy=PRIORITY`.
- Support source bind host and port when configured.

### Acceptor

- Bind one or more listening ports from config.
- Accept TCP first, then resolve the session from the first inbound message.
- Allow multiple configured sessions on the same accept port.
- Enforce `AllowedRemoteAddresses` after session resolution.

### Session Engine

- Send logon automatically for initiator sessions.
- Reply to inbound logon for acceptor sessions.
- Maintain sender and target seqnums across reconnects.
- Queue out-of-order incoming messages and release them after resend recovery.
- Generate `ResendRequest` and `SequenceReset` with FIX.4.4 semantics.
- Keep reset behaviors:
  - `ResetOnLogon`
  - `ResetOnLogout`
  - `ResetOnDisconnect`
- Keep optional behaviors:
  - `CheckCompID`
  - `CheckLatency`
  - `MaxLatency`
  - `PersistMessages`
  - `SendNextExpectedMsgSeqNum`

### Message Handling Strategy

- Parse session/admin messages into typed Rust structs.
- Keep non-admin application messages as raw frames plus minimally parsed header values.
- Do not build a full typed FIX.4.4 application model unless a concrete business flow requires it later.

## Config Parsing Requirements

The Rust config parser must preserve these QuickFIX behaviors:

- repeated `[SESSION]` sections
- `[DEFAULT]` merging
- key lookup case insensitivity
- whitespace stripping around section names, keys, and values
- empty values
- optional environment-variable expansion
- duplicate session detection

## Persistence Strategy

Start with behavioral compatibility rather than storage redesign.

Recommended initial path:

- keep file-backed persistence
- keep session creation time
- keep next sender and target seqnums
- keep outbound message persistence for resend support

If operational cutover compatibility matters, keep the same file naming and logical structure as the current C++ store:

- `.body`
- `.header`
- `.seqnums`
- `.session`

If later profiling shows this is a bottleneck, hide storage behind a Rust trait and swap in a more efficient index implementation without changing session semantics.

## Delivery Order

1. Create Rust workspace or crate layout.
2. Implement `wire` parser and encoder.
3. Implement `session` state machine.
4. Implement initiator transport.
5. Implement acceptor transport.
6. Implement file store and file log.
7. Implement config parser and typed settings model.
8. Add parity and regression tests.
9. Run comparative testing against the current C++ engine.

## Milestones

### M1: Wire Layer

- [x] Parse partial TCP frames correctly.
- [x] Extract complete FIX frames from a byte buffer.
- [x] Validate `BodyLength` and `CheckSum`.
- [x] Decode required admin fields without dictionary support.
- [x] Encode admin/session messages with correct length and checksum.

### M2: Session Core

- [x] Implement session state struct and timers.
- [x] Implement outbound logon.
- [x] Implement inbound logon response path.
- [x] Implement heartbeat and test-request flow.
- [x] Implement logout flow.
- [x] Implement resend request and gap-fill handling.
- [x] Implement queued out-of-order processing.

### M3: Initiator

- [x] Implement reconnect scheduler.
- [x] Implement failover host selection.
- [x] Apply socket options from config.
- [x] Bind initiator sessions to session actors.

### M4: Acceptor

- [x] Implement port listeners.
- [x] Implement lazy session lookup from first inbound logon.
- [x] Enforce allowed remote address checks.
- [x] Support multiple sessions per accept port.

### M5: Config, Store, and Logs

- [x] Parse QuickFIX config format.
- [x] Merge defaults into sessions.
- [x] Implement file-backed store.
- [x] Implement file-backed event and message logs.

### M6: Validation and Benchmarks

- [ ] Add parser tests using fragmented-message fixtures.
- [ ] Add host-failover tests.
- [ ] Add config parsing tests.
- [ ] Add seqnum and resend parity tests.
- [ ] Benchmark parser throughput and reconnect/session churn.

## Suggested Test Sources in This Repository

- `src/C++/test/SocketAcceptorTestCase.cpp`
- `src/C++/test/SocketConnectionTestCase.cpp`
- `src/C++/test/HostDetailsProviderTestCase.cpp`
- `src/C++/test/SessionSettingsTestCase.cpp`
- `bin/cfg/tradeclient.cfg`
- `bin/cfg/ordermatch.cfg`

## Open Questions

- Should the Rust implementation preserve the current file-store format exactly, or only preserve behavior?
- Should the first Rust cut expose a library API only, or also replace the example binaries with Rust examples?
- Should env-var expansion in config be included in the first cut or deferred until parity testing demands it?
- Should `CheckLatency` default behavior match QuickFIX exactly in the first cut or be feature-flagged?

## Latest Verification

- `cargo test` from `rust/quickfix-fix44` passed after formatting with 38 passing tests.

## Working Rules For Future Sessions

- Do not expand scope beyond FIX.4.4 unless explicitly requested.
- Do not reintroduce dictionary validation unless explicitly requested.
- Prefer consistency-preserving behavior over clever redesigns in the first implementation.
- Profile before adding micro-optimizations.
- Update this tracker whenever a milestone, decision, or scope boundary changes.
