# How It Works - Architecture

## Overview

SuperSafe is a three-stage pipeline: **Intercept, Isolate, Review**. Every file downloaded by an AI agent passes through all three stages before it can reach your real filesystem.

## The Three Stages

### Stage 1: Intercept (FileSystemWatcher)

```
+------------------+     FileSystemWatcher     +------------------+
|  AI Agent writes  | -----------------------> |  Watcher detects  |
|  file to staging  |     (instant trigger)    |  new file event   |
+------------------+                           +------------------+
```

A PowerShell `FileSystemWatcher` monitors the staging folder. The moment a new file appears, the watcher fires. It waits for the file to finish writing (by attempting to acquire an exclusive file lock - if it succeeds, no other process is writing to it), then immediately moves it to the quarantine drive.

**Why move instead of copy?** The file must not remain on the local filesystem. Moving is immediate - the file is off your local drive in under 2 seconds (measured in real-world testing).

### Stage 2: Isolate (Removable Drive)

```
+------------------+     Move-Item             +------------------+
|  staging/         | -----------------------> |  quarantine/       |
|  file.exe         |     (immediate)           |  file.exe          |
|  (local disk)     |                          |  (removable drive) |
+------------------+                           +------------------+
```

The file now lives on a removable drive (SD card, USB stick). This drive has been locked down:
- **No execute permission** - files cannot run, even by double-clicking
- **Physically removable** - can be ejected at any time
- **Isolated filesystem** - not part of your OS drive

The watcher writes a `REVIEW_REQUEST.txt` file next to the quarantined file with all metadata:
- Filename
- Full path on quarantine drive
- File size
- File extension
- SHA256 hash
- Timestamp

### Stage 3: Review (LLM)

```
+------------------+     Piped prompt          +------------------+
|  Watcher creates  | -----------------------> |  LLM reviews      |
|  review prompt    |     (stdin to CLI)       |  file metadata     |
+------------------+                           +------------------+
                                                        |
                                               +--------+--------+
                                               |                  |
                                            SAFE            DANGEROUS
                                               |                  |
                                        +------+------+    +------+------+
                                        | Move to     |    | Delete from |
                                        | approved/   |    | quarantine  |
                                        +-------------+    +------+------+
                                                                  |
                                                           if delete fails:
                                                           EJECT DRIVE
                                                           if eject fails:
                                                           FORMAT DRIVE
                                                           if format fails:
                                                           MANUAL UNPLUG
```

The watcher constructs a detailed prompt containing:
1. The file metadata (name, size, type, SHA256 hash)
2. A list of known safe companies from config
3. Rules for what makes a file safe or dangerous
4. Instructions to respond with exactly one line: `SAFE: ...` or `DANGEROUS: ...`

This prompt is piped to the configured LLM CLI tool. The LLM analyzes the metadata and outputs its verdict to stdout. The watcher captures that output and parses it.

**The watcher - not the LLM - enforces the verdict.** The LLM only outputs text saying "SAFE" or "DANGEROUS". It does not move, delete, or touch any files. The PowerShell script parses the LLM's output and performs the actual move or delete. This separation means:
- The LLM can't bypass the verdict system
- Any LLM works, even ones that can't execute commands (like Ollama)
- If the LLM is compromised, the worst it can do is output a wrong verdict

## Verdict Enforcement

```
Verdict says:               Watcher does:
-----------------           ---------------
SAFE: filename - reason     Move to approved folder
DANGEROUS: filename - why   Delete from quarantine
(anything else)             Leave for manual review
(no verdict at all)         Leave for manual review
```

The watcher reads the verdict from two sources (in priority order):
1. The LLM's stdout output (trusted - comes from the process we launched, works with any LLM)
2. `LAST_VERDICT.txt` on the quarantine drive (fallback for tool-using LLMs like Claude Code)

If deletion of a dangerous file fails (file locked, permissions issue, malware resistance), the system escalates through increasingly aggressive countermeasures:

```
Delete fails --> emergency-eject.ps1:
                    |
                    +--> Method 1: Shell eject (safe removal)
                    |        |
                    |        +--> SUCCESS: Drive ejected, threat isolated
                    |        +--> FAIL: try next method
                    |
                    +--> Method 2: Mountvol eject (force unmount)
                    |        |
                    |        +--> SUCCESS: Drive unmounted, threat isolated
                    |        +--> FAIL: try next method
                    |
                    +--> Method 3: Format drive (nuclear option)
                    |        |
                    |        +--> SUCCESS: Drive wiped, threat destroyed
                    |        +--> FAIL: manual intervention needed
                    |
                    +--> Manual: Physically unplug the drive
```

## Data Flow Summary

```
AI Agent
    |
    v
[staging_folder] -- local disk, monitored by FileSystemWatcher
    |
    | Move-Item (instant)
    v
[quarantine_drive] -- removable media, execute-denied
    |
    | LLM reviews metadata (filename, size, hash, extension)
    |
    +---> SAFE -----> [approved_folder] -- local disk, safe to use
    |
    +---> DANGEROUS -> deleted from quarantine drive
    |                  (or drive ejected/formatted if delete fails)
    |
    +---> UNCLEAR ---> stays on quarantine drive for manual review
```

## File Artifacts

| File | Location | Purpose | Lifetime |
|------|----------|---------|----------|
| `REVIEW_REQUEST.txt` | Quarantine drive | File metadata for logging | Deleted after review |
| `LAST_VERDICT.txt` | Quarantine drive | Verdict file (optional, tool-using LLMs only) | Deleted after enforcement |
| `YYYY-MM-DD_HH-mm-ss_filename.txt` | Verdict log folder | Permanent record | Permanent |
| `security-events.log` | Config-defined path | Emergency eject events | Permanent |

## Why This Architecture?

**Why not scan the file with antivirus instead?**
Antivirus catches known malware. It doesn't catch a legitimate-looking installer from an unknown source, a typosquatted filename, or a suspiciously small executable. The LLM review is a heuristic layer that catches social engineering patterns.

**Why not just sandbox the agent?**
You should - and this system works alongside sandboxing. But sandboxes have escapes, and downloaded files eventually need to leave the sandbox. The quarantine gate is the checkpoint between sandbox and real filesystem.

**Why a removable drive instead of a quarantine folder?**
A quarantine folder is still on your hard drive. A determined piece of malware could potentially escape to other locations on the same drive. A removable drive is a physically separate device. Ejecting it creates a real, physical air gap that no software can cross.

**Why does the watcher enforce verdicts instead of the LLM?**
Separation of concerns. The LLM is an advisor, not an executor. If the LLM is compromised or confused, the worst it can do is output a wrong verdict - it can't directly move files to your real filesystem. The watcher script, which you control and can audit, is the only thing that touches your approved folder.
