# Run in 64-bit Windows PowerShell on the target OS; no administrator or Python required.
# Only system DLLs are loaded. The binaries being inspected are never executed.
param([string]$Manifest = (Join-Path $PSScriptRoot 'windows-imports.json'))
$ErrorActionPreference = 'Stop'
if (-not [Environment]::Is64BitProcess -or -not [Environment]::Is64BitOperatingSystem -or
    $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') {
    throw 'Run this audit from native x64 Windows PowerShell.'
}
$m = Get-Content -LiteralPath $Manifest -Raw | ConvertFrom-Json
if ($m.schema -ne 1 -or @($m.files).Count -eq 0) { throw 'Invalid import manifest.' }
$root = Split-Path -Parent (Resolve-Path -LiteralPath $Manifest).Path
$files = @{}
foreach ($f in $m.files) {
    if ($f.machine -ne 34404 -or $f.file -notmatch '^[A-Za-z0-9_.-]+\.(exe|dll)$') {
        throw 'Unexpected binary name or architecture.'
    }
    $hash = (Get-FileHash -LiteralPath (Join-Path $root $f.file) -Algorithm SHA256).Hash
    if ($hash -ne $f.sha256) { throw "Manifest hash mismatch: $($f.file)" }
    $files[$f.file.ToLowerInvariant()] = $f
}
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class RFImports {
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true, ExactSpelling=true)]
    public static extern IntPtr LoadLibraryExW(string name, IntPtr reserved, uint flags);
    [DllImport("kernel32.dll", EntryPoint="GetProcAddress", CharSet=CharSet.Ansi, ExactSpelling=true)]
    public static extern IntPtr ByName(IntPtr module, string name);
    [DllImport("kernel32.dll", EntryPoint="GetProcAddress", ExactSpelling=true)]
    public static extern IntPtr ByOrdinal(IntPtr module, IntPtr ordinal);
    [DllImport("kernel32.dll", ExactSpelling=true)]
    public static extern bool FreeLibrary(IntPtr module);
}
'@
$modules = @{}
$issues = New-Object 'System.Collections.Generic.List[object]'
$checked = 0
try {
    foreach ($f in $m.files) {
        foreach ($i in $f.imports) {
            $dll = $i.dll.ToLowerInvariant()
            if ($dll -notmatch '^[a-z0-9_.-]+\.dll$') { throw "Unexpected import DLL: $dll" }
            $bundled = $files.ContainsKey($dll)
            if (-not $bundled -and -not $modules.ContainsKey($dll)) {
                # LOAD_LIBRARY_SEARCH_SYSTEM32: do not search the current directory or PATH.
                $modules[$dll] = [RFImports]::LoadLibraryExW($dll, [IntPtr]::Zero, 0x800)
            }
            foreach ($s in $i.symbols) {
                $checked++
                $symbol = if ($null -ne $s.name) { $s.name } else { "#$($s.ordinal)" }
                $reason = $null
                if ($bundled) {
                    $matches = @($files[$dll].exports | Where-Object {
                        if ($null -ne $s.name) { $_.name -ceq $s.name }
                        else { $_.ordinal -eq $s.ordinal }
                    })
                    if ($matches.Count -eq 0) { $reason = 'bundled export missing' }
                    elseif ($matches[0].forwarder) { $reason = 'bundled forwarded export requires manual verification' }
                } else {
                    $h = $modules[$dll]
                    if ($h -eq [IntPtr]::Zero) { $reason = 'system DLL unavailable or failed to load' }
                    else {
                        $ptr = if ($null -ne $s.name) { [RFImports]::ByName($h, $s.name) }
                               else { [RFImports]::ByOrdinal($h, [IntPtr]([int]$s.ordinal)) }
                        if ($ptr -eq [IntPtr]::Zero) { $reason = 'system export unavailable' }
                    }
                }
                if ($reason) {
                    $issues.Add([pscustomobject]@{ file=$f.file; dll=$dll; symbol=$symbol;
                        delay=[bool]$i.delay; reason=$reason })
                }
            }
        }
    }
} finally {
    foreach ($h in $modules.Values) {
        if ($h -ne [IntPtr]::Zero) { [void][RFImports]::FreeLibrary($h) }
    }
}
$os = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$required = @($issues | Where-Object { -not $_.delay })
$optional = @($issues | Where-Object { $_.delay })
$report = [pscustomobject]@{ build=$os.CurrentBuild; ubr=$os.UBR; checked=$checked;
    requiredIssues=$required.Count; delayIssues=$optional.Count; issues=@($issues.ToArray()) }
$out = Join-Path $root 'windows-import-report.json'
$report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $out -Encoding UTF8
Write-Host "Windows $($os.CurrentBuild).$($os.UBR): $checked imports; $($required.Count) required, $($optional.Count) delay-load findings."
$issues | Format-Table -AutoSize
Write-Host "Report: $out"
if ($required.Count) { exit 1 }
