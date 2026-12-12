# Bug Regression Ledger

This document catalogs non-trivial system bugs discovered during the development of Conduit, their root cause analysis, the reproductive test cases authored to prove the failure, and the verified resolution.

---

### Bug 001: Userspace CoW Base Inode Mutation on Shared Hardlinks

- **Category**: Storage Virtualization
- **Reproduction Test**: `tests/regression/test_bug_001_cow_hardlink_leak.sh`
- **Symptom**: When a container process opened and truncated an existing file in `rootfs/`, the underlying base image layer in `~/.conduit/blobs/` was mutated simultaneously.
- **Root Cause**: The userspace CoW shadow tree initialized files via hardlinks (`cp -al` / `ln`). When a write occurred, the kernel followed the existing inode rather than creating a new private copy, violating base layer immutability.
- **Fix**: Implemented `conduit::cow_break_link`. Before modifying any file, Conduit queries `stat` for `nlink > 1`. If hardlinks are present, it copies the bytes to a private temporary file, unlinks the hardlinked path, atomically replaces it, and logs the link-break event in `cow_journal.log`.

---

### Bug 002: Escaped Double Quote Truncation in JSON Tokenizer

- **Category**: Parser / Serialization
- **Reproduction Test**: `tests/regression/test_bug_002_json_escaped_quote.sh`
- **Symptom**: Manifests or commands containing escaped double quotes (e.g. `\"argument\"`) suffered truncated strings or corrupted subsequent JSON keys.
- **Root Cause**: Regular expressions in Bash matched the first unescaped quote without correctly tracking backslash escape parity.
- **Fix**: Integrated a recursive descent tokenizer and Python/regex accelerated query path that evaluates character escape states prior to field boundary termination.

---

### Bug 003: Infinite Loop on Self-Referencing DAG Dependencies

- **Category**: Orchestration / Graph Theory
- **Reproduction Test**: `tests/regression/test_bug_003_dag_self_cycle.sh`
- **Symptom**: A service specifying `depends_on: [itself]` or circular two-node dependencies caused `conduit compose up` to hang indefinitely.
- **Root Cause**: Topological sort implementations that rely on basic recursion without node coloring fail to distinguish back-edges from cross-edges.
- **Fix**: Standardized on Kahn's in-degree queue algorithm. If the count of resolved nodes does not equal the total number of graph vertices upon queue exhaustion, `ERR_DAG_CYCLE` (code 70) is thrown and the cycle is printed to stderr.

---

### Bug 004: Inverted Resource Destruction in Signal Cleanup Stack

- **Category**: Process Supervision / Signal Handling
- **Reproduction Test**: `tests/regression/test_bug_004_signal_cleanup_lifo.sh`
- **Symptom**: On SIGINT (Ctrl+C), container unmount commands failed with `Device or resource busy`.
- **Root Cause**: Cleanup callbacks were executed in First-In-First-Out (FIFO) registration order. The parent rootfs directory was targeted for removal before child volume mounts were unmounted.
- **Fix**: Re-engineered `_CONDUIT_CLEANUP_STACK` as a strict Last-In-First-Out (LIFO) stack. The most recently registered mount or proxy process is torn down first.

---

### Bug 005: IPAM Subnet Boundary Allocation Wrap-around

- **Category**: Virtual Networking / IPAM
- **Reproduction Test**: `tests/regression/test_bug_005_ipam_subnet_exhaust.sh`
- **Symptom**: When allocating more than 254 containers on a `/24` or `/16` network slice, the lease allocator attempted to assign broadcast address `10.88.0.255`.
- **Root Cause**: Missing strict boundary guards on host address octets.
- **Fix**: Added explicit upper bound checks (`candidate <= 254`) and immediate exit status `ERR_IPAM_EXHAUSTED` (code 52) when the pool capacity is reached.

---

### Bug 006: Opaque Directory Masking premature marker purging

- **Category**: OCI Layer Unioning
- **Reproduction Test**: `tests/regression/test_bug_006_whiteout_opaque_dir.sh`
- **Symptom**: Directories marked with `.wh..wh..opq` were deleting unrelated sibling files in other directories.
- **Root Cause**: Single-pass find command applied deletions globally across directories instead of scoping each opaque marker to its immediate parent.
- **Fix**: Separated whiteout processing into two isolated passes: Pass 1 processes `.wh..wh..opq` scoped strictly to the enclosing directory; Pass 2 cleans up `.wh.<name>` individual file deletion markers.

---

### Bug 007: json_get Returned Nested Keys for Missing Paths

- **Category**: Parser / Serialization
- **Reproduction Test**: `tests/regression/test_bug_007_json_get_missing_path.sh`
- **Symptom**: `json_get "name"` on `{"meta": {"name": "web"}}` printed `web` and succeeded, so `json_require_keys` accepted documents that lacked a required top-level key. `null` values came back as `None`, and paths with chained indexes such as `ports[0][1]` failed.
- **Root Cause**: Any exception in the python3 evaluator (a missing key included) fell through to the regex fallback, which only matches the last path component anywhere in the document. Values were printed with Python's `print`.
- **Fix**: The python3 evaluator now exits 0 (found), 1 (missing) or 2 (document did not parse); only exit 2 reaches the regex fallback. Index chains are parsed explicitly, and `null`/`true`/`false` are printed in JSON form (also in `json_get_array_elements`).

### Bug 008: Raw Control Characters in Serialized JSON Strings

- **Category**: Parser / Serialization
- **Reproduction Test**: `tests/regression/test_bug_008_json_escape_control_chars.sh`
- **Symptom**: Values containing ANSI colour codes, `\b`, `\f` or other control bytes produced JSON that strict parsers reject (`Invalid control character`).
- **Root Cause**: `conduit::json_escape` only rewrote `\n`, `\r` and `\t`; RFC 8259 forbids every raw byte in U+0000..U+001F inside strings.
- **Fix**: After the existing replacements, any remaining control byte is written as `\b`, `\f` or `\u00XX`. The extra pass only runs when the string actually contains a control byte.

### Bug 009: Unvalidated Static IP Requests in IPAM

- **Category**: Networking / IPAM
- **Reproduction Test**: `tests/regression/test_bug_009_ipam_static_ip_validation.sh`
- **Symptom**: `conduit::ipam_allocate <net> <id> <ip>` leased the gateway (`10.88.0.1`), the network and broadcast addresses, addresses outside `10.88.0.0/16`, and strings such as `banana`.
- **Root Cause**: The static path only checked for an existing lease, using an unanchored regex on the raw input (`.` matched any character and `10.88.003.007` did not collide with `10.88.3.7`).
- **Fix**: `conduit::ipam_validate_static` checks the dotted quad, octet range, subnet and reserved addresses and returns the canonical form. The collision check compares the first lease field exactly with awk.

### Bug 010: Path Traversal Through CAS Digests

- **Category**: Storage / Security
- **Reproduction Test**: `tests/regression/test_bug_010_cas_digest_traversal.sh`
- **Symptom**: `conduit::cas_get "../../../../../../etc/hostname"` printed the host file, and an image manifest whose layer digest contained `../` could make `image_unpack` extract a file from outside the blob store.
- **Root Cause**: `conduit::cas_path` only stripped the `sha256:` prefix and joined the rest onto `${CONDUIT_BLOB_DIR}/sha256/`.
- **Fix**: `cas_path` now accepts only 64 lowercase hex characters and throws `ERR_INVALID_ARG` otherwise. `cas_has`, `cas_get` and image layer unpacking stop on that error.

### Bug 011: Port Binding Parser Accepted Octal, Overflowing and Unknown-Protocol Specs

- **Category**: Networking / CLI parsing
- **Reproduction Test**: `tests/regression/test_bug_011_port_binding_parse.sh`
- **Symptom**: `-p 08:80` printed `value too great for base` and still returned success with host port `08`; `18446744073709551696:80` wrapped round in bash arithmetic and passed the range check; `8080:80/sctpx` was accepted.
- **Root Cause**: The range check used raw strings in `(( ))`, where leading zeros mean octal and large values overflow, and the protocol suffix was never checked.
- **Fix**: Ports longer than five digits are rejected and the rest are converted with `10#` before the range check (so the output is canonical). The protocol must be `tcp` or `udp` and is lowercased.

### Bug 012: Invalid Volume Specs Copied the Host Root Into the Container

- **Category**: Storage / CLI parsing
- **Reproduction Test**: `tests/regression/test_bug_012_mount_spec_validation.sh`
- **Symptom**: `conduit run -d -v ':/data' image` exited 0, and the container rootfs filled with a copy of the host filesystem (including `/proc`). `-v /srv/data:` was accepted with an empty destination, and a bind source that did not exist or was a regular file was skipped without an error.
- **Root Cause**: `cmd_run` read `parse_mount_spec` through a process substitution, which discards its exit status, so a rejected spec left the source and destination empty. `cp -al "/." ...` then `cp -a "/." ...` treated the empty source as `/`. The parser also accepted empty destinations and never checked that a bind source exists.
- **Fix**: `cmd_run` calls `parse_mount_spec` directly and stops when it fails. The parser rejects empty sources and destinations and bind sources that are not existing directories, and prints the reason on stderr.
### Bug 013: Volume Destinations Could Escape the Container Rootfs

- **Category**: Storage / Security
- **Reproduction Test**: `tests/regression/test_bug_013_mount_destination_containment.sh`
- **Symptom**: `conduit run -d -v /srv/data:../../../../outside image` exited 0 and copied the volume contents into a directory outside the container. A destination that went through a symlink stored in the image and pointing outside the rootfs did the same.
- **Root Cause**: `cmd_run` built the mount point as `${rootfs}/${v_dst#/}` and passed it straight to `mkdir -p` and `cp`, without resolving `..` components or symlinks.
- **Fix**: Before the mount point is created, the rootfs and the destination are resolved with `realpath -m`, which follows existing symlinks. The run stops with an error unless the resolved destination is inside the resolved rootfs. Destinations with `..` that stay inside the rootfs still work.
### Bug 014: The Read-Only Mount Option Was Ignored

- **Category**: Storage
- **Reproduction Test**: `tests/regression/test_bug_014_readonly_mount_option.sh`
- **Symptom**: `conduit run -d -v /srv/data:/data:ro image` mounted the volume writable. Writing `/data/marker.txt` inside the container changed `/srv/data/marker.txt` on the host.
- **Root Cause**: `parse_mount_spec` reported the `ro` option, but `cmd_run` never used it and always populated the mount point with `cp -al`, which hardlinks the host files, so both paths share one inode.
- **Fix**: For a read-only mount the source is copied instead of hardlinked, and write permission is removed from the copy (`chmod -R -h a-w`). Writable mounts keep the hardlink behaviour. A failed copy stops the run.
### Bug 015: Invalid Port Specs and Host IPs Were Silently Ignored

- **Category**: Networking / CLI parsing
- **Reproduction Test**: `tests/regression/test_bug_015_port_host_ip_validation.sh`
- **Symptom**: `conduit run -d -p notaport image` and `conduit run -d -p abc:18081:80 image` exited 0. The invalid port published nothing, and the invalid host IP left the proxy failing to bind in the background.
- **Root Cause**: `cmd_run` read `parse_port_binding` through a process substitution, which discards its exit status, and the three-part form never validated the host IP.
- **Fix**: `cmd_run` calls `parse_port_binding` directly and stops when it fails. `conduit::is_ipv4` checks the host IP is a dotted quad with octets 0-255, and the parser rejects anything else.
### Bug 016: Ephemeral Port Allocation Never Picked 65535

- **Category**: Networking
- **Reproduction Test**: `tests/regression/test_bug_016_ephemeral_port_upper_bound.sh`
- **Symptom**: With `-p 0:80`, the allocator drew host ports from 49152 to 65534 and never chose 65535, although the documented range is 49152-65535.
- **Root Cause**: The candidate was `49152 + (RANDOM % 16383)`. The inclusive range holds 16384 ports, so the largest offset was 16382.
- **Fix**: The offset is `RANDOM % 16384`.
