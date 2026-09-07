
function Protect-Cdoc {
	<#
	.SYNOPSIS
	Protects a CDOC container using one or more recipient certificates resolved by ID.

	.DESCRIPTION
	Resolves 11-digit certificate `ID` codes using `Get-Certificate`, then
	invokes the bundled `utils\cdoc-tool.exe` with the resolved certificates
	(`--rcpt`), input (`--in`) and output (`--out`) paths to perform the
	encryption operation. Supports multiple recipients, file pipeline input
	(e.g. from Get-ChildItem), string pipeline input, and automatic output path resolution.

	.PARAMETER InputFile
	Path to the input file to protect (use in file mode). Supports pipeline input by property name (e.g. FullName, PSPath).

	.PARAMETER InputString
	Input content as a string. Use this parameter or pipe string content to the function.

	.PARAMETER Out
	Optional destination path where the protected file will be written.
	If omitted in file mode, defaults to '<InputFile>.cdoc'.
	If a directory is specified, creates '<BaseName>.cdoc' inside that directory.
	If only a filename is provided, writes to the system temporary directory.

	.PARAMETER ID
	One or more 11-digit certificate identifiers. The function will call `Get-Certificate -ID <ID>` to
	resolve and download the certificates, then pass each certificate file to `cdoc-tool.exe` as `--rcpt`.

	.PARAMETER TempFileName
	Optional name or path for temporary input file created when using `-InputString`.

	.PARAMETER KeepTemp
	Switch to keep the temporary input file created when using `-InputString`.

	.EXAMPLE
	Protect-Cdoc -InputFile C:\data\file.txt -ID 38001085718

	.EXAMPLE
	# Multi-recipient encryption
	Protect-Cdoc -InputFile C:\data\file.txt -Out C:\out\file.cdoc -ID '38001085718', '48001085718'

	.EXAMPLE
	# Pipeline file encryption
	Get-ChildItem C:\Confidential\*.txt | Protect-Cdoc -ID '38001085718'
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory=$true, Position=0, ValueFromPipeline=$true, ValueFromPipelineByPropertyName=$true, ParameterSetName='File')]
		[ValidateNotNullOrEmpty()]
		[Alias('In', 'FullName', 'PSPath', 'Path')]
		[string]
		$InputFile,

		[Parameter(Mandatory=$true, Position=0, ValueFromPipeline=$true, ParameterSetName='String')]
		[ValidateNotNullOrEmpty()]
		[string]
		$InputString,

		[Parameter(Mandatory=$false, ParameterSetName='String')]
		[ValidateNotNullOrEmpty()]
		[string]
		$TempFileName,

		[Parameter(Mandatory=$false, Position=1)]
		[string]
		$Out,

		[Parameter(Mandatory=$true)]
		[ValidatePattern('^\d{11}$')]
		[string[]]
		$ID,

		[Parameter()]
		[switch]
		$KeepTemp
	)

	begin {
		Write-Verbose "Protect-Cdoc started. Parameters: InputFile='$InputFile' Out='$Out' ID=$($ID -join ',') (ParameterSet=$($PSCmdlet.ParameterSetName))"
		# Cache commonly used paths
		$scriptUtils = Join-Path -Path $PSScriptRoot -ChildPath 'utils'
		$cdocExe = Join-Path -Path $scriptUtils -ChildPath 'cdoc-tool.exe'
		$tempPathRoot = [System.IO.Path]::GetTempPath()
		if (-not (Test-Path -LiteralPath $cdocExe)) {
			throw "cdoc-tool.exe not found at '$cdocExe'."
		}
	}

	process {
		# Determine input path: either use provided file or write InputString to a safe temp file
		$inPath = $null
		$cleanupInput = $false
		if ($PSCmdlet.ParameterSetName -eq 'File') {
			if (-not (Test-Path -Path $InputFile)) {
				throw "Input path '$InputFile' was not found."
			}
			$inPath = $InputFile
		}
		else {
			# ParameterSet 'String' - write InputString to temp file
			if ($TempFileName) {
				if ([System.IO.Path]::IsPathRooted($TempFileName) -or $TempFileName.Contains('\') -or $TempFileName.Contains('/')) {
					$tempFile = $TempFileName
				}
				else {
					$tempFile = [System.IO.Path]::Combine($tempPathRoot, $TempFileName)
				}
				$parent = Split-Path -Path $tempFile -Parent
				if ($parent -and -not (Test-Path -LiteralPath $parent)) {
					New-Item -ItemType Directory -Path $parent -Force | Out-Null
				}
			}
			else {
				# Create an atomic temp file and give it a .txt extension
				$tmp = [System.IO.Path]::GetTempFileName()
				$tempFile = [System.IO.Path]::ChangeExtension($tmp, '.txt')
				try { Move-Item -LiteralPath $tmp -Destination $tempFile -Force } catch { }
			}
			Set-Content -Path $tempFile -Value $InputString -Encoding utf8
			$inPath = $tempFile
			# only cleanup the temp input file if user didn't request to keep it
			$cleanupInput = -not $KeepTemp.IsPresent
		}

		# Determine destination output path
		$resolvedOut = $Out
		if ($PSCmdlet.ParameterSetName -eq 'File') {
			if (-not $resolvedOut) {
				# Default: <InputFile>.cdoc
				$resolvedOut = $InputFile + ".cdoc"
			}
			elseif (Test-Path -LiteralPath $resolvedOut -PathType Container) {
				# If -Out points to an existing directory: <Out>\<BaseFileName>.cdoc
				$fileName = [System.IO.Path]::GetFileName($InputFile) + ".cdoc"
				$resolvedOut = [System.IO.Path]::Combine((Resolve-Path -LiteralPath $resolvedOut).ProviderPath, $fileName)
			}
			elseif (-not (Split-Path -Path $resolvedOut -Parent)) {
				# Filename only: write to temp directory
				$resolvedOut = [System.IO.Path]::Combine($tempPathRoot, $resolvedOut)
				Write-Verbose "-Out appears to be filename-only; using temp directory: '$resolvedOut'"
			}
		}
		else {
			# String mode
			if (-not $resolvedOut) {
				$resolvedOut = [System.IO.Path]::Combine($tempPathRoot, "payload_$([Guid]::NewGuid().ToString('N')).cdoc")
			}
			elseif (-not (Split-Path -Path $resolvedOut -Parent)) {
				$resolvedOut = [System.IO.Path]::Combine($tempPathRoot, $resolvedOut)
				Write-Verbose "-Out appears to be filename-only; using temp directory: '$resolvedOut'"
			}
		}

		$outDir = Split-Path -Path $resolvedOut -Parent
		if ($outDir -and -not (Test-Path -Path $outDir)) {
			New-Item -ItemType Directory -Path $outDir -Force | Out-Null
		}

		# Resolve all recipient certificate files
		$certPaths = [System.Collections.Generic.List[string]]::new()
		try {
			foreach ($recipID in $ID) {
				try {
					$cp = Get-Certificate -ID $recipID
				}
				catch {
					throw "Failed to resolve certificate for ID '$recipID': $($_.Exception.Message)"
				}
				if (-not $cp) {
					throw "Failed to resolve certificate for ID '$recipID'."
				}
				$certPaths.Add($cp)
			}

			# Build argument list for cdoc-tool:
			# cdoc-tool.exe --rcpt cert1.cer --rcpt cert2.cer --in input.txt --out output.cdoc
			$argList = [System.Collections.Generic.List[string]]::new()
			foreach ($cp in $certPaths) {
				$argList.Add('--rcpt')
				$argList.Add($cp)
			}
			$argList.Add('--in')
			$argList.Add($inPath)
			$argList.Add('--out')
			$argList.Add($resolvedOut)

			& $cdocExe @argList
			if ($LASTEXITCODE -ne 0) {
				throw "cdoc-tool.exe failed with exit code $LASTEXITCODE."
			}
			$outFull = [System.IO.Path]::GetFullPath($resolvedOut)
			Write-Verbose "cdoc-tool.exe completed successfully; output at '$outFull'"
			# Emit the absolute output file path so callers can pipe the result
			Write-Output $outFull
		}
		finally {
			foreach ($cp in $certPaths) {
				if ($cp -and $tempPathRoot -and $cp.StartsWith($tempPathRoot, [System.StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $cp)) {
					Write-Verbose "Removing temporary certificate file '$cp'"
					Remove-Item -LiteralPath $cp -Force -ErrorAction SilentlyContinue
				}
			}
			if ($cleanupInput -and $inPath -and (Test-Path -LiteralPath $inPath)) {
				Write-Verbose "Removing temporary input file '$inPath'"
				Remove-Item -LiteralPath $inPath -Force -ErrorAction SilentlyContinue
			}
		}
	}
}
