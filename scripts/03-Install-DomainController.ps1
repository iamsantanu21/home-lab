# Steps 3-7: static IP, AD DS + DNS roles, new forest lab.local. Runs from the host via PowerShell Direct.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\LabCommon.ps1"
$local = Wait-LabServerAdmin
"Connected to $($Lab.DcName) as $($local.UserName)"

Invoke-Command -VMName $Lab.DcName -Credential $local -ArgumentList $Lab -ScriptBlock {
    param($Lab)
    $ErrorActionPreference = 'Stop'
    if ($env:COMPUTERNAME -ne $Lab.DcName) { throw "Unexpected computer name $env:COMPUTERNAME" }
    $nic = Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1
    if (-not (Get-NetIPAddress -IPAddress $Lab.DcIP -ErrorAction SilentlyContinue)) {
        Set-NetIPInterface -InterfaceIndex $nic.ifIndex -Dhcp Disabled
        $null = New-NetIPAddress -InterfaceIndex $nic.ifIndex -IPAddress $Lab.DcIP -PrefixLength $Lab.Prefix -DefaultGateway $Lab.Gateway
    }
    Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses $Lab.DcIP
    Install-WindowsFeature AD-Domain-Services, DNS -IncludeManagementTools | Select-Object Success, RestartNeeded, ExitCode
}

$role = Invoke-Command -VMName $Lab.DcName -Credential $local -ScriptBlock { (Get-CimInstance Win32_ComputerSystem).DomainRole }
if ($role -eq 5) {
    'DC01 is already a domain controller, skipping promotion.'
} else {
    $dsrm = ConvertTo-SecureString (Get-LabSecret 'DSRM') -AsPlainText -Force
    Invoke-Command -VMName $Lab.DcName -Credential $local -ArgumentList $Lab, $dsrm -ScriptBlock {
        param($Lab, $Dsrm)
        Install-ADDSForest -DomainName $Lab.Domain -DomainNetbiosName $Lab.NetBIOS -InstallDns `
            -SafeModeAdministratorPassword $Dsrm -NoRebootOnCompletion -Force -WarningAction SilentlyContinue |
            Select-Object Status, Message
    }
    Restart-LabVM $Lab.DcName
    Start-Sleep -Seconds 60
}

$dom = Get-LabCredential "$($Lab.NetBIOS)\Administrator" 'ServerAdmin'
$null = Wait-LabVM $Lab.DcName $dom
Invoke-Command -VMName $Lab.DcName -Credential $dom -ArgumentList $Lab -ScriptBlock {
    param($Lab)
    for ($i = 0; $i -lt 60; $i++) { try { $d = Get-ADDomain -ErrorAction Stop; break } catch { Start-Sleep 10 } }
    if (-not $d) { throw 'Active Directory did not come up.' }
    $d | Select-Object DNSRoot, NetBIOSName, DomainMode, PDCEmulator | Format-List
    # DNS creates the AD-integrated zones a few minutes after the first start. DHCP and domain join both need them.
    $need = $Lab.Domain, "_msdcs.$($Lab.Domain)"
    for ($i = 0; $i -lt 120; $i++) {
        $zones = @((Get-DnsServerZone -ErrorAction SilentlyContinue).ZoneName)
        if (-not ($need | Where-Object { $_ -notin $zones })) { break }
        Start-Sleep 10
    }
    if ($need | Where-Object { $_ -notin $zones }) { throw "DNS zones missing: $($need -join ', ')" }
    Get-DnsServerZone | Format-Table ZoneName, ZoneType, IsDsIntegrated
}
