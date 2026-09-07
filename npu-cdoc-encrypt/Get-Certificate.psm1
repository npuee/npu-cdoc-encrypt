function Get-EsteidCertificate {
    param(
        [string]$ID
    )
    # Set some parameters
    $EstIDLdapURL = "esteid.ldap.sk.ee"
    $EstIDLdapPort = 636
    $EstIDLdapDN = "dc=ESTEID,c=EE"
    $NationalIDDN = "*ou=Authentication,o=Identity card of Estonian citizen,dc=ESTEID,c=EE"

    Write-Verbose "Downloading certificate from esteid.ldap.sk.ee for ID '$ID'"

    # Define LDAP connection
    $ldapdn = 'LDAP://' + $EstIDLdapURL + ":" + $EstIDLdapPort + "/" + $EstIDLdapDN
    $auth = [System.DirectoryServices.AuthenticationTypes]::Anonymous
    $ldap = $null
    $ds = $null

    try {
        $ldap = New-Object System.DirectoryServices.DirectoryEntry($ldapdn, $null, $null, $auth)

        # LDAP Searcher
        $ds = New-Object System.DirectoryServices.DirectorySearcher($ldap)
        $IDCodeFilter = "(serialNumber=PNOEE-$ID)"
        $ds.Filter = $IDCodeFilter
        [void]$ds.PropertiesToLoad.Add("usercertificate;binary")

        $SearchResults = $ds.FindAll()

        $certBytes = $null
        foreach ($result in $SearchResults) {
            if ($result.Path -like $NationalIDDN) {
                if ($result.Properties['usercertificate;binary'].Count -gt 0) {
                    $value = $result.Properties['usercertificate;binary'][0]
                    if ($value -is [byte[]]) {
                        $certBytes = $value
                    }
                    else {
                        try {
                            $certBytes = [System.Convert]::FromBase64String($value)
                        } catch {
                            $certBytes = [System.Text.Encoding]::Default.GetBytes($value.ToString())
                        }
                    }
                    break
                }
            }
        }
        return $certBytes
    }
    catch {
        Write-Verbose "SK LDAP lookup failed for ID '$ID': $($_.Exception.Message)"
        return $null
    }
    finally {
        if ($ds) { $ds.Dispose() }
        if ($ldap) { $ldap.Dispose() }
    }
}

function Get-ThalesCertificate {
    param(
        [string]$ID
    )
    # Set Thales / Zetes production parameters
    $ThalesLdapURL = "ldap.eidpki.ee"
    $ThalesLdapPort = 636
    $ThalesLdapDN = "dc=ldap,dc=eidpki,dc=ee"
    $NationalIDDN = "*ou=Authentication,o=IdentityCardEstonianCitizen,dc=ESTEID,c=EE,dc=ldap,dc=eidpki,dc=ee"

    Write-Verbose "Downloading certificate from ldap.eidpki.ee for ID '$ID'"

    # Define LDAP connection (Zetes LDAP requires FastBind)
    $ldapdn = 'LDAP://' + $ThalesLdapURL + ":" + $ThalesLdapPort + "/" + $ThalesLdapDN
    $auth = [System.DirectoryServices.AuthenticationTypes]::FastBind
    $ldap = $null
    $ds = $null

    try {
        $ldap = New-Object System.DirectoryServices.DirectoryEntry($ldapdn, $null, $null, $auth)

        # LDAP Searcher
        $ds = New-Object System.DirectoryServices.DirectorySearcher($ldap)
        $IDCodeFilter = "(serialNumber=PNOEE-$ID)"
        $ds.Filter = $IDCodeFilter
        [void]$ds.PropertiesToLoad.Add("usercertificate;binary")

        $SearchResults = $ds.FindAll()
        $certBytes = $null
        foreach ($result in $SearchResults) {
            if ($result.Path -like $NationalIDDN) {
                if ($result.Properties['usercertificate;binary'].Count -gt 0) {
                    $value = $result.Properties['usercertificate;binary'][0]
                    if ($value -is [byte[]]) {
                        $certBytes = $value
                    }
                    else {
                        try {
                            $certBytes = [System.Convert]::FromBase64String($value)
                        } catch {
                            $certBytes = [System.Text.Encoding]::Default.GetBytes($value.ToString())
                        }
                    }
                    break
                }
            }
        }
        return $certBytes
    }
    catch {
        Write-Verbose "Thales/Zetes LDAP lookup failed for ID '$ID': $($_.Exception.Message)"
        return $null
    }
    finally {
        if ($ds) { $ds.Dispose() }
        if ($ldap) { $ldap.Dispose() }
    }
}

function Get-Certificate {
    <#
    .SYNOPSIS
    Downloads a recipient certificate identified by `ID` to a temporary location.

    .DESCRIPTION
    Resolves an 11-digit `ID` from SK ID Solutions (esteid.ldap.sk.ee) or Thales/Zetes (ldap.eidpki.ee)
    and writes the certificate bytes to a temporary file, returning the full path. Throws an error on failure.

    .PARAMETER ID
    11-digit numeric certificate identifier. Accepts pipeline input.

    .PARAMETER Out
    Optional destination path for the saved certificate.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true, Position=0, ValueFromPipeline=$true)]
        [ValidatePattern('^\d{11}$')]
        [string]
        $ID,

        [Parameter(Mandatory=$false, Position=1)]
        [ValidateNotNullOrEmpty()]
        [string]
        $Out
    )

    process {
        $certBytes = Get-EsteidCertificate -ID $ID
        if (-not $certBytes) {
            $certBytes = Get-ThalesCertificate -ID $ID
        }
        if (-not $certBytes) {
            throw "Could not retrieve certificate for ID '$ID'"
        }

        # Determine target path: use provided -Out or user's temp folder
        $tempDir = [System.IO.Path]::GetTempPath()
        $fileName = "cert_$ID.cer"
        if ($Out) {
            if (Test-Path -LiteralPath $Out -PathType Container) {
                $tempPath = [System.IO.Path]::Combine((Resolve-Path -LiteralPath $Out).ProviderPath, $fileName)
            }
            else {
                $tempPath = $Out
            }
            $parent = Split-Path -Path $tempPath -Parent
            if ($parent -and -not (Test-Path -LiteralPath $parent)) {
                New-Item -ItemType Directory -Path $parent -Force | Out-Null
            }
        }
        else {
            $tempPath = [System.IO.Path]::Combine($tempDir, $fileName)
        }

        [System.IO.File]::WriteAllBytes($tempPath, $certBytes)
        Write-Verbose "Wrote certificate to $tempPath"
        return $tempPath
    }
}
