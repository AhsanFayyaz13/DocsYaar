# Read-only checks for the bundled samples and local test outputs only.
param([switch]$Imported)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$inputs = @('docs_yaar/assets/sample', $(if ($Imported) {'docs_yaar/build/import-check/edited'} else {'docs_yaar/build/fidelity/edited'}))
$failures = @()
if (Get-Process WINWORD,EXCEL,POWERPNT -ErrorAction SilentlyContinue) {
    throw 'Close existing Office sessions before running the isolated checks.'
}

$word = New-Object -ComObject Word.Application
try {
    $word.AutomationSecurity = 3
    $word.DisplayAlerts = 0
    $lists = foreach ($inputFile in $inputs) {
        $doc = $word.Documents.Open((Join-Path $root "$inputFile.docx"), $false, $true, $false)
        try {
            $markers = foreach ($para in $doc.Paragraphs) {
                if ($para.Range.Text -match '^(First bullet|Second bullet|Numbered item)') {
                    [string]$para.Range.ListFormat.ListString
                }
            }
            if ($inputFile -like '*edited') {
                $last = $doc.Paragraphs.Last.Range
                if ($last.Text.Trim() -ne 'Reviewed by DocsYaar' -or $last.Words.Item(3).Font.Bold -ne -1) { $failures += 'Appended bold text' }
            }
            $markers -join '|'
        } finally { $doc.Close(0) }
    }
    Write-Output "Word markers $($lists[0]) -> $($lists[1])"
    if (!$lists[0] -or $lists[0] -cne $lists[1]) { $failures += 'Word list markers' }
} finally { if ($word.Documents.Count -eq 0) { $word.Quit() } }

$excel = New-Object -ComObject Excel.Application
try {
    $excel.AutomationSecurity = 3
    $excel.DisplayAlerts = $false
    $formats = foreach ($inputFile in $inputs) {
        $book = $excel.Workbooks.Open((Join-Path $root "$inputFile.xlsx"), 0, $true)
        try {
            $sheet = $book.Worksheets.Item(1)
            $average = $sheet.Range('D6')
            Write-Host "Excel $inputFile D6 $($average.Text) $($average.Formula)"
            if ($average.Formula -ne '=AVERAGE(D3:D5)') { $failures += 'Average formula' }
            if ($inputFile -like '*edited' -and ($sheet.Range('D3').Value2 -ne 62 -or [Math]::Abs($average.Value2 - 179/3) -gt 0.00001)) { $failures += 'Recalculation' }
            if ($inputFile -like '*edited' -and $average.Text.Replace(',', '.') -ne '59.67') { $failures += 'Average display' }
            $average.NumberFormat
        } finally { $book.Close($false) }
    }
    if ($formats[0] -ne $formats[1]) { $failures += 'Excel D6 format' }
} finally { if ($excel.Workbooks.Count -eq 0) { $excel.Quit() } }

$ppt = New-Object -ComObject PowerPoint.Application
try {
    $ppt.AutomationSecurity = 3
    foreach ($inputFile in $inputs) {
        $deck = $ppt.Presentations.Open((Join-Path $root "$inputFile.pptx"), -1, 0, 0)
        try {
            $shapes = $deck.Slides.Item(2).Shapes
            $text = $shapes.Item(2).TextFrame.TextRange
            if ($text.Paragraphs().Count -ne 2) { $failures += 'PPTX paragraph count' }
            foreach ($level in 1,2) {
                $p = $text.Paragraphs($level,1)
                if ($p.IndentLevel -ne $level -or $p.ParagraphFormat.Bullet.Visible -ne -1) { $failures += "PPTX level $level" }
            }
            Write-Output "PowerPoint $inputFile box X=$($shapes.Item(3).Left)"
            if ($inputFile -like '*edited' -and ($shapes.Item(3).Left -ne 444 -or $deck.Slides.Item(1).Shapes.Item(1).TextFrame.TextRange.Text -ne 'ChurnGuard AI - Revised')) { $failures += 'PPTX edits' }
        } finally { $deck.Close() }
    }
} finally { if ($ppt.Presentations.Count -eq 0) { $ppt.Quit() } }
if ($failures.Count) { throw ($failures -join ', ') }
