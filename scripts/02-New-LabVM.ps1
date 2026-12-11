# Creates one VM and starts an unattended Windows install.
# Usage: .\02-New-LabVM.ps1 -Role Server   (or -Role Client)
param(
    [Parameter(Mandatory)][ValidateSet('Server', 'Client')][string]$Role,
    [long]$MemoryBytes = 2GB
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\LabCommon.ps1"

if ($Role -eq 'Server') { $name = $Lab.DcName;     $iso = $Lab.ServerIso; $xml = 'server.xml'; $secret = 'ServerAdmin' }
else                    { $name = $Lab.ClientName; $iso = $Lab.ClientIso; $xml = 'client.xml'; $secret = 'ClientAdmin' }
if (Get-VM -Name $name -ErrorAction SilentlyContinue) { throw "$name already exists. Remove it yourself if you want a rebuild." }

# IMAPI2 hands back a COM stream, which needs a small C# helper to write to disk
if (-not ('IsoWriter' -as [type])) {
    Add-Type -TypeDefinition @'
using System; using System.IO; using System.Runtime.InteropServices; using System.Runtime.InteropServices.ComTypes;
public static class IsoWriter {
    public static void Write(object comStream, string path, int blockSize, int blocks) {
        IStream s = (IStream)comStream; byte[] buf = new byte[blockSize];
        IntPtr read = Marshal.AllocHGlobal(4);
        try { using (FileStream f = File.Create(path)) {
            while (blocks-- > 0) { s.Read(buf, blockSize, read); f.Write(buf, 0, Marshal.ReadInt32(read)); } } }
        finally { Marshal.FreeHGlobal(read); }
    }
}
'@
}

# Put the answer file on a small second ISO. Windows Setup finds it there by itself.
$vmDir = Join-Path $Lab.Root "vm\$name"
$stage = Join-Path $vmDir 'answer'
$null = New-Item -ItemType Directory -Force -Path $stage
$text = (Get-Content "$PSScriptRoot\answer-files\$xml" -Raw).
    Replace('__ADMIN_PASSWORD__', (Get-LabSecret $secret)).Replace('__TIMEZONE__', (Get-TimeZone).Id)
[IO.File]::WriteAllText("$stage\autounattend.xml", $text)
$fsi = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
$fsi.FileSystemsToCreate = 3
$fsi.VolumeName = 'ANSWER'
$fsi.Root.AddTree($stage, $false)
$img = $fsi.CreateResultImage()
$answerIso = "$vmDir\answer.iso"
[IsoWriter]::Write($img.ImageStream, $answerIso, $img.BlockSize, $img.TotalBlocks)
Remove-Item "$stage\autounattend.xml" -Confirm:$false

# A private switch keeps the lab's DHCP server away from the home network
if (-not (Get-VMSwitch -Name $Lab.Switch -ErrorAction SilentlyContinue)) {
    $null = New-VMSwitch -Name $Lab.Switch -SwitchType Private
}

$null = New-VM -Name $name -Generation 2 -MemoryStartupBytes $MemoryBytes -Path (Join-Path $Lab.Root 'vm') `
    -NewVHDPath "$vmDir\$name.vhdx" -NewVHDSizeBytes 60GB -SwitchName $Lab.Switch
Set-VM -Name $name -ProcessorCount 2 -DynamicMemory -MemoryMinimumBytes 1GB -MemoryMaximumBytes 3GB `
    -AutomaticCheckpointsEnabled $false -CheckpointType Standard -AutomaticStartAction Nothing
Set-VMVideo -VMName $name -ResolutionType Single -HorizontalResolution 1280 -VerticalResolution 800
Add-VMDvdDrive -VMName $name -Path $iso
Add-VMDvdDrive -VMName $name -Path $answerIso
Set-VMFirmware -VMName $name -FirstBootDevice (Get-VMDvdDrive -VMName $name | Where-Object Path -eq $iso)
Enable-VMIntegrationService -VMName $name -Name 'Guest Service Interface'

Start-VM -Name $name
# Answer "Press any key to boot from CD or DVD"
1..12 | ForEach-Object { try { Send-LabKey $name } catch {}; Start-Sleep -Milliseconds 800 }
"$name created, Windows Setup is starting."
