[CmdletBinding()]
param([switch]$Test, [string]$OutputDirectory)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (!(Test-Path -LiteralPath $compiler -PathType Leaf)) {
    $compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe'
}
if (!(Test-Path -LiteralPath $compiler -PathType Leaf)) {
    throw 'The Windows .NET Framework C# compiler was not found.'
}

$sources = @('Program.cs', 'Docker.cs', 'Startup.cs', 'FolderConnections.cs', 'FolderProgram.cs', 'WindowsFolderDialog.cs') | ForEach-Object { Join-Path $PSScriptRoot $_ }
if (!$OutputDirectory) { $OutputDirectory = $root }
[IO.Directory]::CreateDirectory($OutputDirectory) | Out-Null
$output = Join-Path $OutputDirectory 'CodeUniverse.exe'
$folderOutput = Join-Path $OutputDirectory 'CodeUniverseFolder.exe'
$references = @('/reference:System.Web.Extensions.dll', '/reference:System.Windows.Forms.dll')
& $compiler /nologo /target:exe /platform:anycpu /optimize+ /codepage:65001 $references /main:Program "/out:$output" $sources
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $compiler /nologo /target:exe /platform:anycpu /optimize+ /codepage:65001 $references /main:FolderProgram "/out:$folderOutput" $sources
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if ($Test) {
    $testDirectory = Join-Path $root 'tmp'
    [IO.Directory]::CreateDirectory($testDirectory) | Out-Null
    $testOutput = Join-Path $testDirectory ('cu-launcher-' + [Guid]::NewGuid() + '.exe')
    try {
        & $compiler /nologo /target:exe /platform:anycpu /codepage:65001 $references /main:SmokeTests "/out:$testOutput" $sources (Join-Path $PSScriptRoot 'SmokeTests.cs')
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        & $testOutput
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    } finally {
        if (Test-Path -LiteralPath $testOutput -PathType Leaf) { Remove-Item -LiteralPath $testOutput }
    }
}
Write-Output $output, $folderOutput
