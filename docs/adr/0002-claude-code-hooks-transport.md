# 0002: Claude Code hooks reach the island over a local HTTP server

- Status: Accepted
- Date: 2026-12-19

## Context
The island shows Claude Code sessions that wait for the user. Claude Code reports session activity through
hooks configured in `~/.claude/settings.json`. The island needs each event's payload and the hook process's
environment (`TERM_PROGRAM`, `CLAUDE_CODE_ENTRYPOINT`, `VSCODE_PID`, `TERM_SESSION_ID`, `__CFBundleIdentifier`)
to know where the session runs. It must also answer `PermissionRequest` with an allow or deny decision.

## Decision
- The app runs an HTTP server on `127.0.0.1:52815`, path `/dynamic-island/hook`. Every request must carry
  `Authorization: Bearer <token>`. The token is 32 random bytes kept in
  `~/Library/Application Support/DynamicIsland/hook-authorization` (mode 0600).
- Every event except SessionStart uses an `http` hook. These hooks have the port and the literal token header
  written in at install time. They pass the environment as headers through `allowedEnvVars`.
- SessionStart supports only `command` and `mcp_tool` hooks, so it runs `curl`. That command reads the
  token header from the token file at run time with `-H @file`, so the token never appears in the command. It
  times out after 2 s and always exits 0.
- An event from an unknown `session_id` creates the session from its `cwd` and headers. This covers sessions
  that started before the app was running.
- `PermissionRequest` is held up to 30 s for Allow/Deny on the island (hook timeout 35 s). After that the island
  returns no decision, and Claude Code falls back to its own prompt. Every other reply is immediate and empty.
- The installer asks first. It backs up the settings file and merges or removes only entries whose URL or
  command targets `127.0.0.1:*/dynamic-island/hook`. It keeps key order and number spelling.

## Consequences
- When the app is not running, http hooks fail with connection refused. That is a non-blocking error, but
  Claude Code shows a "hook failed" notice for PreToolUse in the transcript.
- The token is stored in `settings.json`, which other local users may be able to read. It only guards a
  loopback server.
- If another process holds port 52815, the island cannot hear Claude Code. The app reports this at launch.
