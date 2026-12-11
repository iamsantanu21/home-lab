# Shared settings and helpers. Dot-source this from the other scripts.
# Needs: Windows 10/11 Pro with Hyper-V, and membership of "Hyper-V Administrators".

$Lab = @{
    Root       = 'E:\AD-Home-Lab'
    Switch     = 'AD-Lab'
    Domain     = 'lab.local'
    NetBIOS    = 'LAB'
    DcName     = 'DC01'
    DcIP       = '192.168.10.10'
    ClientName = 'PC01'
    Gateway    = '192.168.10.1'
    Prefix     = 24
    ServerIso  = 'E:\AD-Home-Lab\iso\SERVER_EVAL_x64FRE_en-us.iso'
    ClientIso  = 'E:\AD-Home-Lab\iso\WIN10_22H2_ENTERPRISE_EVAL_x64_en-us.iso'
    SecretFile = 'E:\AD-Home-Lab\secrets\lab-credentials.json'   # outside the repo
}

function New-LabPassword {
    # 16 random characters plus a fixed suffix that satisfies Windows complexity rules
    $chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789'.ToCharArray()
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    $out = for ($i = 0; $i -lt 16; $i++) {
        $b = New-Object byte[] 4
        $rng.GetBytes($b)
        $chars[[BitConverter]::ToUInt32($b, 0) % $chars.Length]
    }
    (-join $out) + '-aA7'
}

function Get-LabSecret {
    param([Parameter(Mandatory)][string]$Name)
    if (-not (Test-Path $Lab.SecretFile)) { throw "Run 01-New-LabSecrets.ps1 first." }
    (Get-Content $Lab.SecretFile -Raw | ConvertFrom-Json).$Name
}

function Get-LabCredential {
    param([Parameter(Mandatory)][string]$User, [Parameter(Mandatory)][string]$SecretName)
    $sec = ConvertTo-SecureString (Get-LabSecret $SecretName) -AsPlainText -Force
    New-Object System.Management.Automation.PSCredential($User, $sec)
}

function Wait-LabVM {
    # Waits until PowerShell Direct answers with the given credential
    param([string]$VMName, [pscredential]$Credential, [int]$TimeoutMinutes = 60)
    $end = (Get-Date).AddMinutes($TimeoutMinutes)
    while ((Get-Date) -lt $end) {
        try {
            return Invoke-Command -VMName $VMName -Credential $Credential -ErrorAction Stop -ScriptBlock { $env:COMPUTERNAME }
        } catch { Start-Sleep -Seconds 15 }
    }
    throw "$VMName did not answer within $TimeoutMinutes minutes."
}

function Wait-LabServerAdmin {
    # DC01 takes plain "Administrator" before promotion, but only "LAB\Administrator" afterwards.
    # Returns whichever credential works.
    param([int]$TimeoutMinutes = 60)
    $end = (Get-Date).AddMinutes($TimeoutMinutes)
    while ((Get-Date) -lt $end) {
        foreach ($user in "$($Lab.NetBIOS)\Administrator", 'Administrator') {
            $cred = Get-LabCredential $user 'ServerAdmin'
            try {
                $null = Invoke-Command -VMName $Lab.DcName -Credential $cred -ErrorAction Stop -ScriptBlock { 1 }
                return $cred
            } catch { }
        }
        Start-Sleep -Seconds 15
    }
    throw "$($Lab.DcName) did not answer within $TimeoutMinutes minutes."
}

function Restart-LabVM {
    # Clean shutdown through Hyper-V integration services, then start. Two things to avoid here:
    # - Restart-VM is a hard reset and lost settings on a freshly promoted domain controller.
    # - Windows refuses new sign-ins between DC promotion and the restart, so a remote command cannot do it.
    param([string]$VMName)
    Stop-VM -Name $VMName -Force
    if ((Get-VM $VMName).State -ne 'Off') { throw "$VMName did not shut down cleanly." }
    Start-VM -Name $VMName
}

function Get-LabVMWmi {
    param([string]$VMName)
    Get-WmiObject -Namespace root\virtualization\v2 -Class Msvm_ComputerSystem -Filter "ElementName='$VMName'"
}

function Send-LabKey {
    # Presses a key on the VM console (virtual key code, 13 = Enter)
    param([string]$VMName, [int]$KeyCode = 13)
    $kb = (Get-LabVMWmi $VMName).GetRelated('Msvm_Keyboard') | Select-Object -First 1
    $null = $kb.TypeKey($KeyCode)
}

function Save-LabScreenshot {
    # Captures the real VM console through Hyper-V's thumbnail API and saves a PNG
    param([string]$VMName, [string]$Path, [int]$Width = 1280, [int]$Height = 800)
    Add-Type -AssemblyName System.Drawing
    $vm = Get-LabVMWmi $VMName
    $svc = Get-WmiObject -Namespace root\virtualization\v2 -Class Msvm_VirtualSystemManagementService
    $settings = $vm.GetRelated('Msvm_VirtualSystemSettingData') |
        Where-Object { $_.VirtualSystemType -eq 'Microsoft:Hyper-V:System:Realized' } | Select-Object -First 1
    $r = $svc.GetVirtualSystemThumbnailImage($settings.Path.Path, $Width, $Height)
    if ($r.ReturnValue -ne 0 -or -not $r.ImageData) { throw "Screenshot failed, code $($r.ReturnValue)" }
    $fmt = [Drawing.Imaging.PixelFormat]::Format16bppRgb565
    $bmp = New-Object Drawing.Bitmap($Width, $Height, $fmt)
    $rect = New-Object Drawing.Rectangle(0, 0, $Width, $Height)
    $bits = $bmp.LockBits($rect, [Drawing.Imaging.ImageLockMode]::WriteOnly, $fmt)
    # The first 4 bytes are a length header, so skip them and copy exactly one frame of pixels
    [Runtime.InteropServices.Marshal]::Copy($r.ImageData, 4, $bits.Scan0, $Width * $Height * 2)
    $bmp.UnlockBits($bits)
    $bmp.Save($Path, [Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    $Path
}
