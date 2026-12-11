# Generates lab-only passwords into a file outside the repo. Never overwrites an existing file.
. "$PSScriptRoot\LabCommon.ps1"
if (Test-Path $Lab.SecretFile) { "Secrets already exist, leaving them alone."; return }

$dir = Split-Path $Lab.SecretFile
$null = New-Item -ItemType Directory -Force -Path $dir
# Only the current user may read the folder
& icacls.exe $dir /inheritance:r /grant:r "$($env:USERDOMAIN)\$($env:USERNAME):(OI)(CI)F" | Out-Null

[ordered]@{
    ServerAdmin = New-LabPassword   # DC01\Administrator, later LAB\Administrator
    DSRM        = New-LabPassword   # Directory Services Restore Mode
    ClientAdmin = New-LabPassword   # PC01\labadmin (local)
    StaffUser   = New-LabPassword   # LAB\jdoe
    ITUser      = New-LabPassword   # LAB\asmith
} | ConvertTo-Json | Out-File $Lab.SecretFile -Encoding ascii
"Secrets written to $($Lab.SecretFile)"
