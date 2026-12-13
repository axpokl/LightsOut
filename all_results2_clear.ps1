param([int]$Start = 0)
$ErrorActionPreference = 'Stop'
if ($Start -eq 0) { $Start = [int](Get-Content -LiteralPath (Join-Path $PSScriptRoot '_make_range2.txt') -TotalCount 1).Trim() }
if ($Start -lt 100) { throw 'Start must be H100 or later.' }
foreach ($name in @('all_results2_a.txt','all_results2_b.txt')) {
 $path = Join-Path $PSScriptRoot $name
 if (-not (Test-Path -LiteralPath $path)) { continue }
 $keep = [Collections.Generic.List[string]]::new()
 $retain = $true
 foreach ($line in Get-Content -LiteralPath $path) {
  if ($line -match '^=+\s+.*_H(\d+)\.exe\s+N=(\d+)\s+=+') { $retain = [int]$Matches[1] -lt $Start }
  if ($retain) { $keep.Add($line) }
 }
 [IO.File]::WriteAllLines($path,$keep,[Text.UTF8Encoding]::new($false))
}
