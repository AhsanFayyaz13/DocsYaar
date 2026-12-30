# Run after flutter test --dart-define=PREVIEW=true test/toolbar_test.dart.
# Read only the three generated copies. Leave existing Office sessions alone.
$ErrorActionPreference = 'Stop'
if (Get-Process WINWORD,EXCEL,POWERPNT -ErrorAction SilentlyContinue) {
    throw 'Close existing Office sessions before running these checks.'
}
$base = Join-Path (Split-Path $PSScriptRoot -Parent) 'docs_yaar\build\a2\check'
$word = New-Object -ComObject Word.Application
try {
    $word.AutomationSecurity = 3
    $word.DisplayAlerts = 0
    $doc = $word.Documents.Open("$base.docx", $false, $true, $false)
    try {
        if ($doc.Tables.Count -ne 2 -or $doc.Words.Item(1).Font.Italic -ne -1) {
            throw 'Word table or italic formatting missing.'
        }
        "Word $($word.Version) verified two tables and italic text."
    } finally { $doc.Close(0) }
} finally { if ($word.Documents.Count -eq 0) { $word.Quit() } }

$excel = New-Object -ComObject Excel.Application
try {
    $excel.AutomationSecurity = 3
    $excel.DisplayAlerts = $false
    $book = $excel.Workbooks.Open("$base.xlsx", 0, $true)
    try {
        $sheet = $book.Worksheets.Item(1)
        $cell = $sheet.Range('B3')
        if ($book.Worksheets.Count -ne 2 -or $cell.Formula -ne '=10+10' -or
            $cell.NumberFormat -ne '0.00' -or $cell.Value2 -ne 20 -or
            $sheet.Range('D3').Value2 -ne 62 -or $sheet.Range('D6').NumberFormat -ne '0.00') {
            throw 'Excel formula, result or decimal format changed.'
        }
        "Excel $($excel.Version) verified B3 $($cell.Text) and D6 $($sheet.Range('D6').Text)."
    } finally { $book.Close($false) }
} finally { if ($excel.Workbooks.Count -eq 0) { $excel.Quit() } }

$power = New-Object -ComObject PowerPoint.Application
try {
    $power.AutomationSecurity = 3
    $power.DisplayAlerts = 1
    $deck = $power.Presentations.Open("$base.pptx", -1, 0, 0)
    try {
        $notes = foreach ($shape in $deck.Slides.Item(1).NotesPage.Shapes) {
            if ($shape.HasTextFrame) { $shape.TextFrame.TextRange.Text }
        }
        if ($deck.Slides.Count -ne 3 -or ($notes -join ' ') -notmatch 'Talk about churn' -or
            $deck.Slides.Item(1).CustomLayout.Index -ne $deck.Slides.Item(2).CustomLayout.Index -or
            $deck.Slides.Item(3).Shapes.Item(1).TextFrame.TextRange.Text -ne 'Project Overview') {
            throw 'PowerPoint slide order, layout or speaker notes changed.'
        }
        "PowerPoint $($power.Version) verified three slides, duplicate layout and speaker notes."
    } finally { $deck.Close() }
} finally { if ($power.Presentations.Count -eq 0) { $power.Quit() } }
