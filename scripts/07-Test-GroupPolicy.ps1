# Step 18: signs in to PC01 once as jdoe and proves the Control Panel policy applies.
# Uses a one-time automatic sign-in with the generated lab password, and removes it straight afterwards.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\LabCommon.ps1"
$dom = Get-LabCredential "$($Lab.NetBIOS)\Administrator" 'ServerAdmin'
$staff = Get-LabCredential 'jdoe' 'StaffUser'
$images = Join-Path (Split-Path $PSScriptRoot) 'docs\images'
$null = Wait-LabVM $Lab.ClientName $dom

$signedIn = Invoke-Command -VMName $Lab.ClientName -Credential $dom -ScriptBlock {
    [bool](Get-Process explorer -IncludeUserName -ErrorAction SilentlyContinue | Where-Object UserName -like '*\jdoe')
}
if ($signedIn) {
    'jdoe is already signed in at the console.'
} else {
    Invoke-Command -VMName $Lab.ClientName -Credential $dom -ArgumentList $Lab, $staff -ScriptBlock {
        param($Lab, $Staff)
        $ErrorActionPreference = 'Stop'
        # Finish Windows first-run setup if it is still waiting for answers
        $oobe = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE'
        foreach ($n in 'LaunchUserOOBE', 'DefaultAccountAction', 'DefaultAccountSAMName', 'DefaultAccountSID') {
            Remove-ItemProperty $oobe -Name $n -ErrorAction SilentlyContinue
        }
        # Skip the per-user privacy questions and the welcome animation
        $pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OOBE'
        $null = New-Item $pol -Force
        Set-ItemProperty $pol -Name DisablePrivacyExperience -Value 1 -Type DWord
        $wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
        Set-ItemProperty $wl -Name EnableFirstLogonAnimation -Value 0 -Type DWord
        Remove-ItemProperty $wl -Name AutoLogonSID -ErrorAction SilentlyContinue
        Set-ItemProperty $wl -Name DefaultUserName -Value $Staff.UserName
        Set-ItemProperty $wl -Name DefaultDomainName -Value $Lab.NetBIOS
        Set-ItemProperty $wl -Name DefaultPassword -Value $Staff.GetNetworkCredential().Password
        Set-ItemProperty $wl -Name AutoLogonCount -Value 1 -Type DWord
        Set-ItemProperty $wl -Name AutoAdminLogon -Value '1'
    }
    Restart-LabVM $Lab.ClientName
    Start-Sleep -Seconds 45
    $null = Wait-LabVM $Lab.ClientName $dom

    try {
        Invoke-Command -VMName $Lab.ClientName -Credential $dom -ArgumentList $Lab -ScriptBlock {
            param($Lab)
            $who = "$($Lab.NetBIOS)\jdoe"
            for ($i = 0; $i -lt 90; $i++) {
                $shell = Get-Process explorer -IncludeUserName -ErrorAction SilentlyContinue | Where-Object UserName -eq $who
                if ($shell) { break }
                Start-Sleep 5
            }
            if (-not $shell) { throw 'jdoe did not reach the desktop.' }
            "Signed in at the console: $who"
        }
    } finally {
        Invoke-Command -VMName $Lab.ClientName -Credential $dom -ScriptBlock {
            $wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
            Remove-ItemProperty $wl -Name DefaultPassword -ErrorAction SilentlyContinue
            Remove-ItemProperty $wl -Name AutoLogonCount -ErrorAction SilentlyContinue
            Set-ItemProperty $wl -Name AutoAdminLogon -Value '0'
            # Windows' own temporary setup account, no longer needed
            $tmp = Get-LocalUser defaultuser0 -ErrorAction SilentlyContinue
            if ($tmp) {
                Get-CimInstance Win32_UserProfile | Where-Object { $_.SID -eq $tmp.SID.Value -and -not $_.Loaded } | Remove-CimInstance
                Remove-LocalUser defaultuser0
            }
            "Automatic sign-in removed: $(-not (Get-ItemProperty $wl).DefaultPassword)"
        }
    }
    Start-Sleep -Seconds 60
}
$null = Wait-LabVM $Lab.ClientName $dom   # the first sign-in keeps the VM busy, so make sure it answers

# Run things inside jdoe's own session: a policy report, then Control Panel
Invoke-Command -VMName $Lab.ClientName -Credential $dom -ArgumentList $Lab -ScriptBlock {
    param($Lab)
    $ErrorActionPreference = 'Stop'
    $report = 'C:\Users\Public\jdoe-policy.txt'
    Remove-Item $report -ErrorAction SilentlyContinue
    $as = New-ScheduledTaskPrincipal -UserId "$($Lab.NetBIOS)\jdoe" -LogonType Interactive
    $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    $q = 'reg query HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer /v NoControlPanel'
    $a = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument "/c (whoami & gpresult /scope user /r & $q) > $report 2>&1"
    $null = Register-ScheduledTask -TaskName LabPolicyReport -Action $a -Principal $as -Settings $set -Force
    Start-ScheduledTask LabPolicyReport
    Start-Sleep 5
    for ($i = 0; $i -lt 30 -and (Get-ScheduledTask LabPolicyReport).State -eq 'Running'; $i++) { Start-Sleep 3 }
    Get-Content $report
    $null = Register-ScheduledTask -TaskName LabOpenControlPanel -Action (New-ScheduledTaskAction -Execute 'control.exe') -Principal $as -Settings $set -Force
    Start-ScheduledTask LabOpenControlPanel
    Start-Sleep 25
    Unregister-ScheduledTask LabPolicyReport, LabOpenControlPanel -Confirm:$false
}
Save-LabScreenshot -VMName $Lab.ClientName -Path (Join-Path $images 'ad-08-control-panel-blocked.png')
