# Inkpoint Windows Installer
$ErrorActionPreference = 'Stop'

$AppName = 'Inkpoint'
$Version = '0.32.3'

$WinX64Url = 'https://download.jiaqi.im/inkpoint/desktop/0.32.3/Inkpoint_0.32.3_x64-setup.exe'
$WinX64Sha256 = '104a1162c90798a1b7cb79c01e480bcf8a0db3017b52f1e6dd6c58d254472e24'

$WinArm64Url = 'https://download.jiaqi.im/inkpoint/desktop/0.32.3/Inkpoint_0.32.3_arm64-setup.exe'
$WinArm64Sha256 = 'e052c60e28c859f7b99b254f912f407d1d502f3dcc796a2382d3ef24570189c8'

function Log-Info($msg) {
    Write-Host "md-editor install: $msg" -ForegroundColor Cyan
}

function Fail-Install($msg) {
    Write-Error "md-editor install error: $msg"
    exit 1
}

function Get-NativeArchitecture {
    # IsWow64Process2 returns the host machine even under x64 or x86 emulation.
    if (-not ('Inkpoint.NativeArchitecture' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

namespace Inkpoint {
    public static class NativeArchitecture {
        [DllImport("kernel32.dll")]
        private static extern IntPtr GetCurrentProcess();

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool IsWow64Process2(
            IntPtr process, out ushort processMachine, out ushort nativeMachine);

        public static ushort GetMachine() {
            ushort processMachine, nativeMachine;
            if (!IsWow64Process2(GetCurrentProcess(), out processMachine, out nativeMachine)) {
                throw new Win32Exception(Marshal.GetLastWin32Error());
            }
            return nativeMachine;
        }
    }
}
'@
    }
    switch ([Inkpoint.NativeArchitecture]::GetMachine()) {
        0x8664 { return 'AMD64' }
        0xAA64 { return 'ARM64' }
        default { throw 'Unsupported native Windows architecture. Inkpoint supports x64 and ARM64.' }
    }
}

try {
    $arch = Get-NativeArchitecture
} catch {
    Fail-Install "Cannot select a native Windows installer: $($_.Exception.Message)"
}

$downloadUrl = ''
$expectedSha = ''

switch ($arch) {
    'AMD64' {
        $downloadUrl = $WinX64Url
        $expectedSha = $WinX64Sha256
    }
    'ARM64' {
        if (-not $WinArm64Url) {
            Fail-Install "Inkpoint $Version has no native Windows ARM64 installer. Choose a release that provides one."
        }
        $downloadUrl = $WinArm64Url
        $expectedSha = $WinArm64Sha256
    }
}

if (-not $downloadUrl) {
    Fail-Install "Download URL for Windows ($arch) is not configured."
}

$tempDir = [System.IO.Path]::GetTempPath()
$installerPath = Join-Path $tempDir "md-editor-setup-$Version.exe"

try {
    Log-Info "Downloading $AppName $Version for Windows ($arch)..."
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $downloadUrl -OutFile $installerPath -UseBasicParsing

    if ($expectedSha) {
        Log-Info "Verifying SHA256 hash..."
        $actualSha = (Get-FileHash -Path $installerPath -Algorithm SHA256).Hash.ToLower()
        if ($actualSha -ne $expectedSha) {
            Fail-Install "SHA256 hash mismatch: expected $expectedSha, got $actualSha"
        }
    }

    Log-Info "Running silent installation..."
    $process = Start-Process -FilePath $installerPath -ArgumentList "/S" -PassThru -Wait
    if ($process.ExitCode -ne 0) {
        Fail-Install "Installer exited with code $($process.ExitCode)"
    }

    Log-Info "$AppName $Version has been successfully installed!"
}
finally {
    if (Test-Path $installerPath) {
        Remove-Item -Path $installerPath -Force -ErrorAction SilentlyContinue
    }
}
