param([Parameter(ValueFromRemainingArguments=$true)][string[]]$FlutterArgs)
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '.tools'
if ([IO.Path]::GetPathRoot($root) -ne 'D:\') { throw 'DocsYaar requires D drive.' }
$env:PUB_CACHE = Join-Path $root 'pub'
$env:TEMP = Join-Path $root 'temp'
$env:TMP = $env:TEMP
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$env:DART_SUPPRESS_ANALYTICS = 'true'
New-Item -ItemType Directory -Force -Path $env:PUB_CACHE,$env:TEMP | Out-Null
Push-Location (Join-Path $PSScriptRoot 'docs_yaar')
try {
  & D:\Flutter\bin\flutter.bat @FlutterArgs
  if ($LASTEXITCODE -ne 0) { throw "Flutter exited with code $LASTEXITCODE" }
} finally { Pop-Location }
