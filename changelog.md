# Changelog

## 0.2.0 — 2026-09-07

- Added: Multi-recipient encryption support (`-ID` parameter now accepts `[string[]]`). `cdoc-tool.exe` receives multiple `--rcpt` flags and temporary certificates are cleaned up in `finally`.
- Added: File pipeline input support (`Get-ChildItem *.txt | Protect-Cdoc -ID ...`).
- Added: Intelligent `-Out` handling: defaults to `<InputFile>.cdoc` if omitted, or resolves target file path when `-Out` points to a destination directory.
- Added: Production Thales / Zetes LDAP support (`ldap.eidpki.ee:636`, Base DN `dc=ldap,dc=eidpki,dc=ee`).
- Fixed: Added `[System.DirectoryServices.AuthenticationTypes]::FastBind` to prevent schema discovery errors on Zetes directory servers.
- Fixed: Replaced `exit 1` with `throw` in `Get-Certificate` to prevent terminating interactive PowerShell sessions when an ID is not found.
- Added: Proper `try / finally` disposal of `DirectoryEntry` and `DirectorySearcher` resources.
- Added: Added `-In` alias to `-InputFile` parameter on `Protect-Cdoc`.
- Added: Pipeline support for `-ID` in `Get-Certificate`.

## 0.1.1 — 2026-01-12

- Changed: `Protect-Cdoc` now returns the absolute path of the protected output file (uses `[System.IO.Path]::GetFullPath`).
- Changed: When `-Out` contains only a filename (no directory), `Protect-Cdoc` writes the protected file into the system temporary directory and returns the full path.
- Changed: Verbose messaging updated to indicate when `-Out` was rewritten to the temp directory.
- Updated: `README.md` to document the new behaviors and include an example writing to the temp directory.

Files modified:

- `npu-cdoc-encrypt.psm1` — compute and emit absolute output path; write to temp when `-Out` is filename-only.
- `README.md` — document behavior and add example.

Example usage (writes to temp when `-Out` is filename-only):

```powershell
Get-Content 'C:\data\input.txt' -Raw | Protect-Cdoc -Out 'output.cdoc' -ID '38001085718'
# => prints full path, e.g. C:\Users\<user>\AppData\Local\Temp\output.cdoc
```
