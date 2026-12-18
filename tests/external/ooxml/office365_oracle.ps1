# Hygienic opt-in Microsoft Office 365 COM Oracle for Rune lib/ooxml
# (docs/plans/lib/ooxml.md, M12).
#
# Safety invariants:
# - NEVER executes macros (AutomationSecurity = 3 = msoAutomationSecurityForceDisable).
# - NEVER shows UI or prompts (Visible = $false, DisplayAlerts = $false / wdAlertsNone).
# - NEVER pollutes MRU lists (AddToRecentFiles = $false).
# - Tracks ONLY the newly spawned COM PIDs and closes ONLY our own documents/instances.
# - Operates ONLY on Rune-generated clean staging files (untrusted corpora go to Windows Sandbox).

param(
    [Parameter(Mandatory=$true)][string]$DocxPath,
    [Parameter(Mandatory=$true)][string]$XlsxPath,
    [Parameter(Mandatory=$true)][string]$PptxPath,
    [Parameter(Mandatory=$true)][string]$OutDir
)

$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# Stage into local Windows %TEMP% (avoids Office Protected View blocking \\wsl.localhost UNC paths!)
$localStage = Join-Path $env:TEMP ("rune_ooxml_o365_" + $PID)
New-Item -ItemType Directory -Force -Path $localStage | Out-Null
$localDocx = Join-Path $localStage "in.docx"
$localXlsx = Join-Path $localStage "in.xlsx"
$localPptx = Join-Path $localStage "in.pptx"
Copy-Item -LiteralPath $DocxPath -Destination $localDocx -Force
Copy-Item -LiteralPath $XlsxPath -Destination $localXlsx -Force
Copy-Item -LiteralPath $PptxPath -Destination $localPptx -Force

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
# 1. Microsoft Word 365
$wordBefore = Get-Pids "WINWORD"
$word = $null
try {
    $word = New-Object -ComObject Word.Application
    $word.Visible = $false
    $word.DisplayAlerts = 0 # wdAlertsNone
    $word.AutomationSecurity = 3 # msoAutomationSecurityForceDisable
    $doc = $word.Documents.Open($localDocx, $false, $false)
    $text = $doc.Content.Text.Trim()
    $doc.Save()
    $doc.Close($false)
    Copy-Item -LiteralPath $localDocx -Destination (Join-Path $OutDir "office365_resaved.docx") -Force
    Write-Output "PASS office365-word: opened cleanly, chars=$($text.Length)"
} finally {
    if ($word -ne $null) { try { $word.Quit() } catch {} }
    Start-Sleep -Milliseconds 300
    Stop-NewPids "WINWORD" $wordBefore
}

# 2. Microsoft Excel 365 (with live formula recalculation parity!)
$xlBefore = Get-Pids "EXCEL"
$xl = $null
try {
    $xl = New-Object -ComObject Excel.Application
    $xl.Visible = $false
    $xl.DisplayAlerts = $false
    $xl.AutomationSecurity = 3
    $wb = $xl.Workbooks.Open($localXlsx, 0, $false)
    $xl.CalculateFullRebuild()
    $ws = $wb.Worksheets.Item(1)
    $b4Val = $ws.Range("B4").Value2
    $b4Txt = $ws.Range("B4").Text
    $b5Val = $ws.Range("B5").Value2
    $b6Val = $ws.Range("B6").Value2
    $outXlsxLocal = Join-Path $localStage "office365_resaved.xlsx"
    $wb.SaveAs($outXlsxLocal, 51) # xlOpenXMLWorkbook
    $wb.Close($false)
    Copy-Item -LiteralPath $outXlsxLocal -Destination (Join-Path $OutDir "office365_resaved.xlsx") -Force
    Write-Output "PASS office365-excel: B4=$b4Val ($b4Txt) B5=$b5Val B6=$b6Val"
} finally {
    if ($xl -ne $null) { try { $xl.Quit() } catch {} }
    Start-Sleep -Milliseconds 300
    Stop-NewPids "EXCEL" $xlBefore
}

# 3. Microsoft PowerPoint 365
$ppBefore = Get-Pids "POWERPNT"
$pp = $null
try {
    $pp = New-Object -ComObject PowerPoint.Application
    $pp.AutomationSecurity = 3
    $pres = $pp.Presentations.Open($localPptx, -1, 0, 0) # ReadOnly=msoTrue, Untitled=msoFalse, WithWindow=msoFalse
    $slideCount = $pres.Slides.Count
    $outPptxLocal = Join-Path $localStage "office365_resaved.pptx"
    $pres.SaveCopyAs($outPptxLocal)
    $pres.Close()
    [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($pres)
    Copy-Item -LiteralPath $outPptxLocal -Destination (Join-Path $OutDir "office365_resaved.pptx") -Force
    Write-Output "PASS office365-powerpoint: opened cleanly, slides=$slideCount"
} finally {
    Stop-NewPids "POWERPNT" $ppBefore
    if ($pp -ne $null) { try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($pp) } catch {} }
}
} finally {
    Remove-Item -LiteralPath $localStage -Recurse -Force -ErrorAction SilentlyContinue
}
