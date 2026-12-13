param(
 [string]$InputPath = (Join-Path $PSScriptRoot 'all_results2.txt'),
 [string]$TemplatePath = (Join-Path $PSScriptRoot 'all_results2_template.xlsx'),
 [string]$OutputPath = (Join-Path $PSScriptRoot 'all_results2.xlsx')
)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$culture=[Globalization.CultureInfo]::InvariantCulture
if (-not (Test-Path -LiteralPath $InputPath)) { throw 'Missing all_results2.txt. Run all_results2_calc.bat first.' }
$records=[Collections.Generic.List[object]]::new()
$lang=$null
foreach ($line in Get-Content -LiteralPath $InputPath -Encoding UTF8) {
 if ([string]::IsNullOrWhiteSpace($line)) { continue }
 if ($line -match '^([AB]) N=(\d+)\tmak\tq\tz\tx\tgen\trows\tstatus$') {
  $lang=$Matches[1];$target=[int]$Matches[2]
  continue
 }
 if ($null -eq $lang) { throw "Invalid text header: $line" }
 $fields=$line.Split([char]9)
 if ($fields.Count -ne 8) { throw "Invalid statistics row: $line" }
 $records.Add([pscustomobject]@{ Lang=$lang;N=$target;Version=$fields[0];Mak=$fields[1];Q=$fields[2];Z=$fields[3];X=$fields[4];Gen=$fields[5];Rows=$fields[6];Status=$fields[7] })
}
if ($records.Count -eq 0) { throw 'No statistics to export.' }
$lookup=@{}
foreach ($record in $records) {
 if ($record.Version -notmatch '^H(\d+)$') { throw "Invalid version $($record.Version)" }
 $version=[int]$Matches[1]
 if ($version -lt 100 -or $version -gt 126 -or $record.Lang -notin @('A','B') -or [int]$record.N -notin @(10000,100000,400000,800000,1200000) -or [int]$record.Rows -lt 0 -or [int]$record.Rows -gt 100) { throw 'Invalid statistics record.' }
 if ([int]$record.Rows -eq 0 -and $record.Status -ne 'TIMEOUT') { throw 'Zero samples require TIMEOUT.' }
 $key="$($record.Lang)|$version|$($record.N)"
 if ($lookup.ContainsKey($key)) { throw "Duplicate statistics $key" }
 $lookup[$key]=$record
}
$stage=Join-Path ([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($OutputPath))) ([IO.Path]::GetRandomFileName()+'.xlsx')
Copy-Item -LiteralPath $TemplatePath -Destination $stage
$ns='http://schemas.openxmlformats.org/spreadsheetml/2006/main'
function Set-Number {
 param([xml]$Xml,[Xml.XmlNamespaceManager]$Manager,[string]$Address,$Value)
 $cell=$Xml.SelectSingleNode("//s:c[@r='$Address']",$Manager)
 if ($null -eq $cell) { throw "Missing template cell $Address" }
 $cell.RemoveAttribute('t')
 foreach ($child in @($cell.ChildNodes)) { if ($child.LocalName -in @('v','is')) { [void]$cell.RemoveChild($child) } }
 if ($null -ne $Value -and [string]$Value -ne '') {
  $node=$Xml.CreateElement('v',$ns)
  $node.InnerText=([double]::Parse([string]$Value,$culture)).ToString('0.000',$culture)
  [void]$cell.AppendChild($node)
 }
}
$archive=$null
try {
 $archive=[IO.Compression.ZipFile]::Open($stage,[IO.Compression.ZipArchiveMode]::Update)
 for ($idx=1; $idx -le 5; $idx++) {
  $target=@(10000,100000,400000,800000,1200000)[$idx-1]
  $entry=$archive.GetEntry("xl/worksheets/sheet$idx.xml")
  $reader=[IO.StreamReader]::new($entry.Open())
  try { [xml]$xml=$reader.ReadToEnd() } finally { $reader.Dispose() }
  $manager=[Xml.XmlNamespaceManager]::new($xml.NameTable);$manager.AddNamespace('s',$ns)
  foreach ($lang in @('A','B')) {
   $cols=if ($lang -eq 'A') { @('E','F','G','H','I') } else { @('N','O','P','Q','R') }
   for ($version=100; $version -le 126; $version++) {
    $key="$lang|$version|$target"
    if (-not $lookup.ContainsKey($key)) { continue }
    $record=$lookup[$key];$row=$version-98
    if ($record.Status -eq 'TIMEOUT') {
     # Replace only this total with a visible nonnumeric timeout marker.
     $total = if ($lang -eq 'A') { 'D' } else { 'M' }
     $cell=$xml.SelectSingleNode("//s:c[@r='$total$row']",$manager)
     foreach ($child in @($cell.ChildNodes)) { [void]$cell.RemoveChild($child) }
     $cell.SetAttribute('t','inlineStr')
     $inline=$xml.CreateElement('is',$ns);$text=$xml.CreateElement('t',$ns)
     $text.InnerText='TIMEOUT';[void]$inline.AppendChild($text);[void]$cell.AppendChild($inline)
     continue
    }
    # Keep numeric timings and show the actual sample size in the version label.
    if ([int]$record.Rows -lt 100) {
     $label = if ($lang -eq 'A') { 'A' } else { 'J' }
     $cell=$xml.SelectSingleNode("//s:c[@r='$label$row']",$manager)
     foreach ($child in @($cell.ChildNodes)) { [void]$cell.RemoveChild($child) }
     $cell.SetAttribute('t','inlineStr')
     $inline=$xml.CreateElement('is',$ns);$text=$xml.CreateElement('t',$ns)
     $text.InnerText="$($record.Version)($($record.Rows))"
     [void]$inline.AppendChild($text);[void]$cell.AppendChild($inline)
    }
    $values=@($record.Mak,$record.Q,$record.Z,$record.X,$record.Gen)
    for ($j=0; $j -lt 5; $j++) { Set-Number $xml $manager "$($cols[$j])$row" $values[$j] }
   }
  }
  # Clear cached formula values. Excel recalculates the preserved live formulas.
  foreach ($cell in $xml.SelectNodes('//s:c[s:f]',$manager)) {
   $cell.RemoveAttribute('t')
   foreach ($cache in @($cell.SelectNodes('s:v',$manager))) { [void]$cell.RemoveChild($cache) }
  }
  $entry.Delete()
  $newEntry=$archive.CreateEntry("xl/worksheets/sheet$idx.xml")
  $writer=[IO.StreamWriter]::new($newEntry.Open(),[Text.UTF8Encoding]::new($false))
  try { $writer.Write($xml.OuterXml) } finally { $writer.Dispose() }
 }
 # Recalculate automatically on opening in Excel, including cached formulas.
 $entry=$archive.GetEntry('xl/workbook.xml')
 $reader=[IO.StreamReader]::new($entry.Open())
 try { [xml]$xml=$reader.ReadToEnd() } finally { $reader.Dispose() }
 $manager=[Xml.XmlNamespaceManager]::new($xml.NameTable);$manager.AddNamespace('s',$ns)
 $calc=$xml.SelectSingleNode('/s:workbook/s:calcPr',$manager)
 if ($null -eq $calc) { $calc=$xml.CreateElement('calcPr',$ns);[void]$xml.DocumentElement.AppendChild($calc) }
 $calc.SetAttribute('calcMode','autoNoTable');$calc.SetAttribute('fullCalcOnLoad','1');$calc.SetAttribute('forceFullCalc','1')
 $entry.Delete();$newEntry=$archive.CreateEntry('xl/workbook.xml')
 $writer=[IO.StreamWriter]::new($newEntry.Open(),[Text.UTF8Encoding]::new($false))
 try { $writer.Write($xml.OuterXml) } finally { $writer.Dispose() }
 $archive.Dispose();$archive=$null
 Move-Item -LiteralPath $stage -Destination $OutputPath -Force
 Write-Host "Wrote $OutputPath"
} finally {
 if ($null -ne $archive) { $archive.Dispose() }
 if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage }
}
