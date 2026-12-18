# Hygienic opt-in Microsoft Office 365 COM Oracle for Rune lib/odf
# (docs/plans/lib/odf.md, M12).
#
# Safety invariants:
# - NEVER executes macros (AutomationSecurity = 3 = msoAutomationSecurityForceDisable).
# - NEVER shows UI or prompts (Visible = $false, DisplayAlerts = $false / wdAlertsNone).
# - NEVER pollutes MRU lists (AddToRecentFiles = $false).
# - Stages files into local Windows %TEMP% to avoid UNC Protected View blocks.
# - Tracks ONLY the newly spawned COM PIDs and closes ONLY our own documents/instances.

param(
    [Parameter(Mandatory=$true)][string]$OdtPath,
    [Parameter(Mandatory=$true)][string]$OdsPath,
    [Parameter(Mandatory=$true)][string]$OdpPath,
    [Parameter(Mandatory=$true)][string]$OutDir
)

$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$localStage = Join-Path $env:TEMP ("rune_odf_o365_" + $PID)
New-Item -ItemType Directory -Force -Path $localStage | Out-Null
$localOdt = Join-Path $localStage "in.odt"
$localOds = Join-Path $localStage "in.ods"
$localOdp = Join-Path $localStage "in.odp"
Copy-Item -LiteralPath $OdtPath -Destination $localOdt -Force
Copy-Item -LiteralPath $OdsPath -Destination $localOds -Force
Copy-Item -LiteralPath $OdpPath -Destination $localOdp -Force

function Get-Pids($name) {
    @(Get-Process -Name $name -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Id)
}

function Stop-NewPids($name, $before) {
    $after = Get-Pids $name
    foreach ($p in $after) {
        if ($before -notcontains $p) {
            Stop-Process -Id $p -Force -ErrorAction SilentlyContinue
        }
    }
}

try {
# 1. Microsoft Word 365 opening & resaving Rune .odt
$wordBefore = Get-Pids "WINWORD"
$word = $null
try {
    $word = New-Object -ComObject Word.Application
    $word.Visible = $false
    $word.DisplayAlerts = 0
    $word.AutomationSecurity = 3
    $doc = $word.Documents.Open($localOdt, $false, $false, $false)
    $text = $doc.Content.Text.Trim()
    $doc.Save()
    $doc.Close($false)
    Copy-Item -LiteralPath $localOdt -Destination (Join-Path $OutDir "office365_resaved.odt") -Force
    Write-Output "PASS office365-word-odt: chars=$($text.Length)"
} finally {
    if ($word -ne $null) { try { $word.Quit() } catch {} }
    Start-Sleep -Milliseconds 300
    Stop-NewPids "WINWORD" $wordBefore
}

# 2. Microsoft Excel 365 opening, recalculating OpenFormula & resaving Rune .ods
$excelBefore = Get-Pids "EXCEL"
$excel = $null
try {
    $excel = New-Object -ComObject Excel.Application
    $excel.Visible = $false
    $excel.DisplayAlerts = $false
    $excel.AutomationSecurity = 3
    $wb = $excel.Workbooks.Open($localOds, 0, $false)
    $ws = $wb.Worksheets.Item(1)
    $a4 = [double]$ws.Range("A4").Value2
    $a8 = [double]$ws.Range("A8").Value2
    $wb.Save()
    $wb.Close($false)
    Copy-Item -LiteralPath $localOds -Destination (Join-Path $OutDir "office365_resaved.ods") -Force
    Write-Output "PASS office365-excel-ods: A4=$a4 A8=$a8"
} finally {
    if ($excel -ne $null) { try { $excel.Quit() } catch {} }
    Start-Sleep -Milliseconds 300
    Stop-NewPids "EXCEL" $excelBefore
}

# 3. Microsoft PowerPoint 365 opening & resaving Rune .odp
$pptBefore = Get-Pids "POWERPNT"
$ppt = $null
try {
    $ppt = New-Object -ComObject PowerPoint.Application
    $ppt.AutomationSecurity = 3
    $pres = $ppt.Presentations.Open($localOdp, 0, 0, 0) # ReadOnly=msoFalse, Untitled=msoFalse, WithWindow=msoFalse
    $slideCount = $pres.Slides.Count
    $pres.Save()
    $pres.Close()
    [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($pres)
    Copy-Item -LiteralPath $localOdp -Destination (Join-Path $OutDir "office365_resaved.odp") -Force
    Write-Output "PASS office365-powerpoint-odp: slides=$slideCount"
} finally {
    Stop-NewPids "POWERPNT" $pptBefore
    if ($ppt -ne $null) { try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($ppt) } catch {} }
}
} finally {
    Remove-Item -LiteralPath $localStage -Recurse -Force -ErrorAction SilentlyContinue
}
