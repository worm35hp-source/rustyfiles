# Run the test binary with a separate settings directory. No installation or shell replacement.
param(
    [ValidateSet('normal','solid','gpu','cpu','no-dcomp','glass')]
    [string]$Mode = 'normal',
    [string]$ConfigDir = (Join-Path $PSScriptRoot 'compat-test-data')
)
$ErrorActionPreference = 'Stop'
$exe = Join-Path $PSScriptRoot 'rustyfiles.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "Missing $exe" }
$config = Join-Path $ConfigDir $Mode
New-Item -ItemType Directory -Force -Path $config | Out-Null
$config = (Resolve-Path -LiteralPath $config).Path
# Only override the child process environment for this invocation.
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $exe
$psi.WorkingDirectory = $PSScriptRoot
$psi.UseShellExecute = $false
foreach ($key in @('RUSTYFILES_NO_BACKDROP','RUSTYFILES_GLASS','RUSTYFILES_RENDERER',
                    'GPUI_DISABLE_DIRECT_COMPOSITION','RUSTYFILES_FAST_START')) {
    $psi.EnvironmentVariables.Remove($key)
}
$psi.EnvironmentVariables['RUSTYFILES_CONFIG_DIR'] = $config
$psi.EnvironmentVariables['RUSTYFILES_MULTI_INSTANCE'] = '1'
$psi.EnvironmentVariables['RUSTYFILES_NO_INDEX'] = '1'
$psi.EnvironmentVariables['RUST_LOG'] = 'info,gpui_windows=debug'
switch ($Mode) {
    'solid' { $psi.EnvironmentVariables['RUSTYFILES_NO_BACKDROP'] = '1' }
    'gpu' { $psi.EnvironmentVariables['RUSTYFILES_RENDERER'] = 'gpu' }
    'cpu' { $psi.EnvironmentVariables['RUSTYFILES_RENDERER'] = 'cpu' }
    'no-dcomp' {
        $psi.EnvironmentVariables['RUSTYFILES_NO_BACKDROP'] = '1'
        $psi.EnvironmentVariables['GPUI_DISABLE_DIRECT_COMPOSITION'] = '1'
    }
    'glass' { $psi.EnvironmentVariables['RUSTYFILES_GLASS'] = '1' }
}
$os = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
Write-Host "Windows build $($os.CurrentBuild).$($os.UBR); mode=$Mode"
Write-Host "Settings and logs: $config"
Write-Host 'During testing, leave the Explorer replacement and Dock integration switches off.'
$p = [System.Diagnostics.Process]::Start($psi)
$p.WaitForExit()
$exit = $p.ExitCode
Write-Host ('Process exit: {0} (0x{1:X8})' -f $exit, $exit)
if ($exit -ne 0) { exit 1 }
