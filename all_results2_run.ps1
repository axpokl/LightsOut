param([switch]$Fresh)
$ErrorActionPreference = 'Stop'
$start = [int](Get-Content -LiteralPath (Join-Path $PSScriptRoot '_make_range2.txt') -TotalCount 1).Trim()
if ($start -lt 100) { throw 'Start must be H100 or later.' }
$versions = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.exe' | ForEach-Object {
 if ($_.Name -match '^diandeng10_[ab]_faster2_png_H(\d+)\.exe$') { [int]$Matches[1] }
} | Where-Object { $_ -ge $start } | Sort-Object -Unique)
if ($versions.Count -eq 0) { throw 'No matching H100 or later executables found. Compile the H programs first.' }
$end = $versions[-1]
for ($v=$start; $v -le $end; $v++) {
 foreach ($lang in @('a','b')) {
  $exe = Join-Path $PSScriptRoot "diandeng10_${lang}_faster2_png_H$v.exe"
  if (-not (Test-Path -LiteralPath $exe)) { throw "Missing executable $exe" }
 }
}
if ($Fresh) { & (Join-Path $PSScriptRoot 'all_results2_clear.ps1') -Start 100 }
else { & (Join-Path $PSScriptRoot 'all_results2_clear.ps1') -Start $start }
$targets = @(10000,100000,400000,800000,1200000)
foreach ($lang in @('b','a')) {
 $log = Join-Path $PSScriptRoot "all_results2_${lang}.txt"
 for ($v=$start; $v -le $end; $v++) {
  $exe = Join-Path $PSScriptRoot "diandeng10_${lang}_faster2_png_H$v.exe"
  foreach ($target in $targets) {
   $first = $target-100
   $last = $target-1
   Write-Host "Running H$v $lang N=$target ($first..$last)"
   Add-Content -LiteralPath $log -Encoding UTF8 -Value "===== $([IO.Path]::GetFileName($exe)) N=$target ====="
   & $exe $first $last 2>&1 | Out-File -LiteralPath $log -Append -Encoding UTF8
   $code = $LASTEXITCODE
   Add-Content -LiteralPath $log -Encoding UTF8 -Value ''
   if ($code -ne 0) { throw "H$v $lang N=$target failed with exit code $code. Log $log" }
  }
 }
}
& (Join-Path $PSScriptRoot 'all_results2_calc.ps1')
Write-Host 'Text statistics completed. Open all_results2.txt; run all_results2_xlsx.bat separately to generate the workbook.'
