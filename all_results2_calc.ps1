param(
 [string]$APath = (Join-Path $PSScriptRoot 'all_results2_a.txt'),
 [string]$BPath = (Join-Path $PSScriptRoot 'all_results2_b.txt'),
 [string]$OutputPath = (Join-Path $PSScriptRoot 'all_results2.txt')
)
$ErrorActionPreference = 'Stop'
$culture = [Globalization.CultureInfo]::InvariantCulture
$number = '[0-9]+(?:\.[0-9]+)?'
$rowPattern = "^\s*(\d+)\s+($number)\s+m\s*($number)\s+c\s*($number)\s+q\s*($number)\s+z\s*($number)\s+d\s*($number)(?:\s+x\s*($number))?\s+g\s*($number)\s*(TRUE|FALSE)\s*$"
function Get-Median {
 param([double[]]$Values)
 if ($null -eq $Values -or $Values.Count -eq 0) { return $null }
 [double[]]$sorted = $Values | Sort-Object
 return $sorted[[int][math]::Floor(($sorted.Count-1)/2)]
}
function Save-Block {
 param([hashtable]$Blocks,$Block)
 if ($null -eq $Block) { return }
 if (($Block.Rows.Count -lt 1 -and -not $Block.TimedOut) -or $Block.Rows.Count -gt 100) { throw "H$($Block.Version) N=$($Block.N) has $($Block.Rows.Count) rows; between 1 and 100 required." }
 if ($Block.Unparsed.Count -gt 0 -and -not $Block.TimedOut) { throw "Unrecognized output in H$($Block.Version) N=$($Block.N): $($Block.Unparsed[0])" }
 $Block.Status = if ($Block.Rows.Count -eq 0) { 'TIMEOUT' } elseif ($Block.Rows.Count -lt 100) { 'PARTIAL' } else { 'OK' }
 $Blocks["$($Block.Version)|$($Block.N)"] = $Block
}
function Read-ResultFile {
 param([string]$Path)
 if (-not (Test-Path -LiteralPath $Path)) { throw "Missing log $Path" }
 $blocks = @{}
 $current = $null
 foreach ($line in Get-Content -LiteralPath $Path) {
  if ($line -match '^=+\s+.*_H(\d+)\.exe\s+N=(\d+)\s+=+') {
   Save-Block $blocks $current
   $version=[int]$Matches[1]; $target=[int]$Matches[2]
   if ($version -lt 100 -or $target -notin @(10000,100000,400000,800000,1200000)) { throw "Invalid block $line" }
   if ($blocks.ContainsKey("$version|$target")) { throw "Duplicate block $line" }
   $current = [pscustomobject]@{ Version=$version; N=$target; Status='OK'; Ended=$false; TimedOut=$false; Unparsed=[Collections.Generic.List[string]]::new(); Mak=$null; Rows=@{}; Q=[Collections.Generic.List[double]]::new(); Z=[Collections.Generic.List[double]]::new(); X=[Collections.Generic.List[double]]::new(); Gen=[Collections.Generic.List[double]]::new() }
   continue
  }
  if ($null -eq $current -or [string]::IsNullOrWhiteSpace($line)) { continue }
  if ($line -eq '# TRUNCATED timeout') {
   if ($current.Ended) { throw "Duplicate truncation marker in $Path" }
   $current.TimedOut=$true; $current.Ended=$true
   continue
  }
  if ($line -match '^# TRUNCATED rows=(\d+)$') {
   if ($current.Ended -or [int]$Matches[1] -ne $current.Rows.Count -or $current.Rows.Count -ge 100) { throw "Invalid truncation marker in $Path" }
   $current.Ended=$true
   continue
  }
  if ($current.Ended) { if ($current.TimedOut) { continue }; throw "Unexpected row after truncation marker in $Path" }
  if ($line -notmatch $rowPattern) { $current.Unparsed.Add($line); continue }
  $row=[int]$Matches[1]
  if ($row -ne $current.N-100+$current.Rows.Count) { throw "Unexpected or duplicate n=$row in H$($current.Version), N=$($current.N)" }
  if ($Matches[10] -ne 'TRUE') { throw "Verification FALSE at H$($current.Version), n=$row" }
  if ($current.Rows.Count -eq 0) { $current.Mak=[double]::Parse($Matches[3],$culture) }
  $current.Q.Add([double]::Parse($Matches[5],$culture))
  $current.Z.Add([double]::Parse($Matches[6],$culture))
  if ($Matches[8]) { $current.X.Add([double]::Parse($Matches[8],$culture)) }
  $current.Gen.Add([double]::Parse($Matches[9],$culture))
  $current.Rows[$row]=$true
 }
 Save-Block $blocks $current
 return $blocks
}
function Format-Value {
 param($Value)
 if ($null -eq $Value) { return '' }
 return ([double]$Value).ToString('0.000',$culture)
}
$aBlocks=Read-ResultFile $APath
$bBlocks=Read-ResultFile $BPath
$lines=[Collections.Generic.List[string]]::new()
$records=[Collections.Generic.List[object]]::new()
foreach ($target in @(10000,100000,400000,800000,1200000)) {
 foreach ($lang in @('A','B')) {
  $blocks = if ($lang -eq 'A') { $aBlocks } else { $bBlocks }
  $lines.Add("$lang N=$target`tmak`tq`tz`tx`tgen`trows`tstatus")
  foreach ($block in @($blocks.Values | Where-Object { $_.N -eq $target } | Sort-Object Version)) {
   $record=[pscustomobject][ordered]@{ Lang=$lang; Version=('H'+$block.Version); N=$target; Mak=(Format-Value $block.Mak); Q=(Format-Value (Get-Median $block.Q)); Z=(Format-Value (Get-Median $block.Z)); X=(Format-Value (Get-Median $block.X)); Gen=(Format-Value (Get-Median $block.Gen)); Rows=$block.Rows.Count; Status=$block.Status }
   $records.Add($record)
   $lines.Add("$($record.Version)`t$($record.Mak)`t$($record.Q)`t$($record.Z)`t$($record.X)`t$($record.Gen)`t$($record.Rows)`t$($record.Status)")
  }
  $lines.Add('')
 }
}
foreach ($key in $aBlocks.Keys) { if (-not $bBlocks.ContainsKey($key)) { throw "Missing matching B result $key" } }
foreach ($key in $bBlocks.Keys) { if (-not $aBlocks.ContainsKey($key)) { throw "Missing matching A result $key" } }
foreach ($version in @($aBlocks.Values | Select-Object -ExpandProperty Version -Unique)) {
 foreach ($target in @(10000,100000,400000,800000,1200000)) {
  if (-not $aBlocks.ContainsKey("$version|$target")) { throw "Missing N=$target for H$version" }
 }
}
[IO.File]::WriteAllText($OutputPath,($lines -join "`r`n")+"`r`n",[Text.UTF8Encoding]::new($false))
Write-Host "Wrote $OutputPath"
