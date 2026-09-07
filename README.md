# npu-cdoc-encrypt

Lightweight PowerShell module to protect CDOC files using Estonian eID recipient certificates. Supports both **SK ID Solutions** (`esteid.ldap.sk.ee`) and **Thales & Zetes** (`ldap.eidpki.ee`) directories.

## Overview

- Primary command: `Protect-Cdoc` — entrypoint to protect a CDOC file or pipeline stream.
- Helper: `Get-Certificate` resolves an 11-digit personal code to an Estonian National personal ID certificate file and saves it to disk.

## Prerequisites

To run `cdoc-tool.exe` successfully, the machine must have the **Microsoft Visual C++ 2015–2022 Redistributable (x64)** installed (minimum version **14.40.33816**).

- [Download latest Visual C++ Redistributable (x64)](https://aka.ms/vs/17/release/vc_redist.x64.exe)

## Quick start

1. Import the module from the module manifest:

```powershell
Import-Module .\npu-cdoc-encrypt\npu-cdoc-encrypt.psd1
```

2. Protect a file (file mode):

```powershell
Protect-Cdoc -InputFile 'C:\data\input.txt' -Out 'C:\data\output.cdoc' -ID '38001085718'
```

3. Multi-recipient encryption:

```powershell
Protect-Cdoc -InputFile 'C:\data\contract.pdf' -ID '38001085718', '48001085718'
```

4. Protect content from the pipeline (string mode):

```powershell
Get-Content 'C:\data\input.txt' -Raw | Protect-Cdoc -Out 'C:\data\output.cdoc' -ID '38001085718'
```

5. Protect multiple files from the pipeline:

```powershell
Get-ChildItem 'C:\Confidential\*.pdf' | Protect-Cdoc -Out 'C:\Encrypted\' -ID '38001085718'
```

## Usage & Commands

### Protect-Cdoc

Protects CDOC content using one or more recipient certificates resolved by 11‑digit personal codes.

```powershell
Protect-Cdoc -InputFile <String> [-Out <String>] -ID <String[]>
Protect-Cdoc -InputString <String> [-Out <String>] -ID <String[]> [-TempFileName <String>] [-KeepTemp]
```

Key behavior:

- Accepts either `-InputFile` / `-In` (file mode) or `-InputString` / pipeline input (string mode).
- Accepts multiple recipients (`-ID '38001085718', '48001085718'`).
- Resolves each recipient certificate using `Get-Certificate` from SK or Thales/Zetes LDAP directories and passes each to `cdoc-tool.exe` as `--rcpt`.
- If `-Out` is omitted in file mode, defaults to `<InputFile>.cdoc`.
- If `-Out` is a directory, writes `<BaseName>.cdoc` inside that directory.
- If `-Out` is filename-only, output is written to the system temp directory; on success the cmdlet emits the absolute output path to the pipeline.
- Temporary certificate and input files are automatically cleaned up in `finally`.

### Get-Certificate

Resolves an 11‑digit certificate identifier and saves the certificate to disk, returning the full path to the saved file.

```powershell
Get-Certificate -ID <String> [-Out <String>]
```

If `-Out` is a directory, the certificate is written as `cert_<ID>.cer`; if `-Out` is a file path it is used directly.

### Parameters (Protect-Cdoc)

- `-InputFile` / `-In` (String): Path to an existing input file. Supports pipeline binding (`FullName`, `PSPath`).
- `-InputString` (String): Raw input content. When used, a temporary `.txt` input file is created unless the pipeline provides a file.
- `-TempFileName` (String): Optional name or path for the temporary input file created when using `-InputString`.
- `-Out` (String): Destination path for the protected output CDOC file. Defaults to `<InputFile>.cdoc` if omitted in file mode.
- `-ID` (String[]): One or more 11‑digit numeric personal identification codes (validated by regex `^\d{11}$`).
- `-KeepTemp` (Switch): Preserve temporary input file created for `-InputString`.

## Examples

### Single and Multi-Recipient File Encryption

```powershell
# Single recipient
Protect-Cdoc -InputFile 'C:\data\input.txt' -ID '38001085718'

# Multiple recipients
Protect-Cdoc -In 'C:\data\input.txt' -Out 'C:\data\shared.cdoc' -ID '38001085718', '48001085718'
```

### Pipeline Batch File Encryption

```powershell
Get-ChildItem 'C:\data\*.txt' | Protect-Cdoc -Out 'C:\encrypted\' -ID '38001085718'
```

### Pipeline String Mode

```powershell
"Secret Password / API Key" | Protect-Cdoc -Out 'credentials.cdoc' -ID '38001085718'
# => writes to system temp directory and emits full path, e.g. C:\Users\<user>\AppData\Local\Temp\credentials.cdoc
```

## Notes

- Targets strictly personal citizen identity cards (`Identity card of Estonian citizen` / `IdentityCardEstonianCitizen`).
- The module depends on `utils\cdoc-tool.exe` to perform the protection.
- Temporary certificate files saved to the system temp directory are removed after `cdoc-tool.exe` completes; use `-KeepTemp` only to preserve temporary input.

## References

- libcdoc — The `cdoc-tool.exe` included with this module is based on the open-eid/libcdoc project (<https://github.com/open-eid/libcdoc/>) and has been adapted for use here. A fork containing the updated source is available at <https://github.com/npuee/libcdoc>.

## Changelog

See `changelog.md` for recent changes and release history.
