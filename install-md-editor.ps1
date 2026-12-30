# Inkpoint Windows Installer
$ErrorActionPreference = 'Stop'

$AppName = 'Inkpoint'
$Version = '0.33.0'

$WinX64Url = 'https://download.jiaqi.im/inkpoint/desktop/0.33.0/Inkpoint_0.33.0_x64-setup.exe'
$WinX64Sha256 = '821531046db8ea3705f3428e40d972360c4cb95236e0930d9aa3aaaa8a13efb2'

$WinArm64Url = 'https://download.jiaqi.im/inkpoint/desktop/0.33.0/Inkpoint_0.33.0_arm64-setup.exe'
$WinArm64Sha256 = '5768ff1defdcfc815d799134f32c31d3485ff1ded2a9720eab2e452300562516'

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
