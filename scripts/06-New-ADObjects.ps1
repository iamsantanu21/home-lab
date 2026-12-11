# Steps 15-17: OUs, users, groups and the Control Panel GPO.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\LabCommon.ps1"
$dom = Get-LabCredential "$($Lab.NetBIOS)\Administrator" 'ServerAdmin'
$staffPw = ConvertTo-SecureString (Get-LabSecret 'StaffUser') -AsPlainText -Force
$itPw = ConvertTo-SecureString (Get-LabSecret 'ITUser') -AsPlainText -Force

Invoke-Command -VMName $Lab.DcName -Credential $dom -ArgumentList $Lab, $staffPw, $itPw -ScriptBlock {
    param($Lab, $StaffPw, $ItPw)
    $ErrorActionPreference = 'Stop'
    $dn = (Get-ADDomain).DistinguishedName

    foreach ($ou in 'LAB-Users', 'LAB-Computers', 'LAB-Admins') {
        if (-not (Get-ADOrganizationalUnit -Filter "Name -eq '$ou'")) { New-ADOrganizationalUnit -Name $ou -Path $dn }
    }
    foreach ($g in 'GG-Staff', 'GG-IT-Admins') {
        if (-not (Get-ADGroup -Filter "Name -eq '$g'")) { New-ADGroup -Name $g -GroupScope Global -GroupCategory Security -Path "OU=LAB-Users,$dn" }
    }
    $people = @(
        @{ Sam = 'jdoe';   First = 'John'; Last = 'Doe';   OU = 'LAB-Users';  Group = 'GG-Staff';     Pw = $StaffPw }
        @{ Sam = 'asmith'; First = 'Anna'; Last = 'Smith'; OU = 'LAB-Admins'; Group = 'GG-IT-Admins'; Pw = $ItPw }
    )
    foreach ($p in $people) {
        if (-not (Get-ADUser -Filter "SamAccountName -eq '$($p.Sam)'")) {
            New-ADUser -Name "$($p.First) $($p.Last)" -GivenName $p.First -Surname $p.Last -SamAccountName $p.Sam `
                -UserPrincipalName "$($p.Sam)@$($Lab.Domain)" -Path "OU=$($p.OU),$dn" -AccountPassword $p.Pw -Enabled $true
        }
        Add-ADGroupMember -Identity $p.Group -Members $p.Sam
    }
    Get-ADComputer $Lab.ClientName | Where-Object DistinguishedName -notlike '*LAB-Computers*' |
        Move-ADObject -TargetPath "OU=LAB-Computers,$dn"

    # Same setting as "Prohibit access to Control Panel and PC settings" = Enabled
    $gpo = 'LAB - Block Control Panel'
    if (-not (Get-GPO -Name $gpo -ErrorAction SilentlyContinue)) {
        $null = New-GPO -Name $gpo -Comment 'Blocks Control Panel and Settings for staff users'
        $null = New-GPLink -Name $gpo -Target "OU=LAB-Users,$dn"
    }
    $null = Set-GPRegistryValue -Name $gpo -Key 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer' `
        -ValueName NoControlPanel -Type DWord -Value 1

    Get-ADOrganizationalUnit -Filter * | Format-Table Name, DistinguishedName
    Get-ADUser -Filter "SamAccountName -eq 'jdoe' -or SamAccountName -eq 'asmith'" | Format-Table SamAccountName, Enabled, DistinguishedName
    foreach ($g in 'GG-Staff', 'GG-IT-Admins') { "$g : " + ((Get-ADGroupMember $g).SamAccountName -join ', ') }
    Get-ADComputer -Filter * | Format-Table Name, DistinguishedName
    (Get-GPInheritance -Target "OU=LAB-Users,$dn").GpoLinks | Format-Table DisplayName, Enabled, Target
}
