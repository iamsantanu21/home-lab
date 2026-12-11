# Steps 12-13: DHCP role, authorization in AD, and the client scope.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\LabCommon.ps1"
$dom = Get-LabCredential "$($Lab.NetBIOS)\Administrator" 'ServerAdmin'
Invoke-Command -VMName $Lab.DcName -Credential $dom -ArgumentList $Lab -ScriptBlock {
    param($Lab)
    $ErrorActionPreference = 'Stop'
    $null = Install-WindowsFeature DHCP -IncludeManagementTools
    & netsh dhcp add securitygroups | Out-Null
    Restart-Service DHCPServer
    $fqdn = "$($Lab.DcName).$($Lab.Domain)"
    if (-not (Get-DhcpServerInDC | Where-Object DnsName -eq $fqdn)) { Add-DhcpServerInDC -DnsName $fqdn -IPAddress $Lab.DcIP }
    # Tells Server Manager that post-install configuration is done
    Set-ItemProperty 'HKLM:\SOFTWARE\Microsoft\ServerManager\Roles\12' -Name ConfigurationState -Value 2
    if (-not (Get-DhcpServerv4Scope -ScopeId 192.168.10.0 -ErrorAction SilentlyContinue)) {
        Add-DhcpServerv4Scope -Name 'LAB Clients' -StartRange 192.168.10.100 -EndRange 192.168.10.200 -SubnetMask 255.255.255.0 -State Active
    }
    Set-DhcpServerv4OptionValue -ScopeId 192.168.10.0 -Router $Lab.Gateway -DnsServer $Lab.DcIP -DnsDomain $Lab.Domain
    Get-DhcpServerv4Scope | Format-Table ScopeId, Name, StartRange, EndRange, State
    Get-DhcpServerv4OptionValue -ScopeId 192.168.10.0 | Format-Table OptionId, Name, Value
}
