# Steps 9-11 and 14: static IP, connectivity tests, domain join, then switch to DHCP.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\LabCommon.ps1"
$local = Get-LabCredential 'labadmin' 'ClientAdmin'
$dom = Get-LabCredential "$($Lab.NetBIOS)\Administrator" 'ServerAdmin'
"Connected to: " + (Wait-LabVM $Lab.ClientName $local)

Invoke-Command -VMName $Lab.ClientName -Credential $local -ArgumentList $Lab, $dom -ScriptBlock {
    param($Lab, $Dom)
    $ErrorActionPreference = 'Stop'
    $nic = Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1
    Set-NetIPInterface -InterfaceIndex $nic.ifIndex -Dhcp Disabled
    if (-not (Get-NetIPAddress -IPAddress 192.168.10.20 -ErrorAction SilentlyContinue)) {
        $null = New-NetIPAddress -InterfaceIndex $nic.ifIndex -IPAddress 192.168.10.20 -PrefixLength $Lab.Prefix -DefaultGateway $Lab.Gateway
    }
    Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses $Lab.DcIP
    Start-Sleep 5
    ping.exe $Lab.DcIP
    Resolve-DnsName $Lab.Domain | Format-Table Name, Type, IPAddress
    Resolve-DnsName "_ldap._tcp.dc._msdcs.$($Lab.Domain)" -Type SRV | Where-Object Type -eq 'SRV' | Format-Table Name, NameTarget, Port
    Add-Computer -DomainName $Lab.Domain -Credential $Dom -Force -WarningAction SilentlyContinue
    'Domain join accepted, rebooting.'
}
Restart-LabVM $Lab.ClientName
Start-Sleep -Seconds 60
$null = Wait-LabVM $Lab.ClientName $dom

Invoke-Command -VMName $Lab.ClientName -Credential $dom -ArgumentList $Lab -ScriptBlock {
    param($Lab)
    $nic = Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1
    Remove-NetRoute -InterfaceIndex $nic.ifIndex -DestinationPrefix '0.0.0.0/0' -Confirm:$false -ErrorAction SilentlyContinue
    Set-NetIPInterface -InterfaceIndex $nic.ifIndex -Dhcp Enabled
    Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ResetServerAddresses
    ipconfig.exe /release | Out-Null
    ipconfig.exe /renew | Out-Null
    ipconfig.exe /all
    "Domain: $((Get-CimInstance Win32_ComputerSystem).Domain)"
    "Secure channel healthy: $(Test-ComputerSecureChannel)"
}
