param([string]$DefaultsDirectory = "")
$ErrorActionPreference = 'Stop'
$source = Split-Path $PSScriptRoot
$usingBuildDefaults = -not [string]::IsNullOrWhiteSpace($DefaultsDirectory)
if (-not $usingBuildDefaults) { $DefaultsDirectory = Join-Path $source 'defaults' }
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('velodrome-demo-config-' + [guid]::NewGuid())
$originalAppData = $env:APPDATA
New-Item -ItemType Directory -Path $testRoot | Out-Null
function Assert($condition, $message) {
    if (-not $condition) { throw $message }
}
function New-Case($name) {
    $directory = Join-Path $testRoot "$name/demo [with spaces]"
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $source 'Initialize-Config.ps1') -Destination $directory
    Copy-Item -LiteralPath $DefaultsDirectory -Destination (Join-Path $directory 'defaults') -Recurse
    $env:APPDATA = Join-Path $testRoot "$name/appdata"
    return $directory
}
function Run-Initializer($directory) {
    & (Join-Path $directory 'Initialize-Config.ps1')
}
try {
    if ($usingBuildDefaults) {
        $roster = Get-Content -LiteralPath (Join-Path $DefaultsDirectory 'riders_config.cfg') -Raw
        $slots = [regex]::Matches($roster, '(?m)^\[rider_(\d+)\]\r?$')
        Assert ($slots.Count -eq 48) 'Windows catalog must contain exactly 48 riders'
        for ($i = 1; $i -le 48; $i++) {
            Assert ($slots[$i - 1].Groups[1].Value -eq ('{0:00}' -f $i)) 'Missing or non-contiguous rider slot'
        }
        Assert ($roster -notmatch 'demo_rider_|Demo Renner') 'Demo rider in Windows catalog'
        Assert ([regex]::Matches($roster, '(?m)^category="men"\r?$').Count -eq 24) 'Missing male riders'
        Assert ([regex]::Matches($roster, '(?m)^category="women"\r?$').Count -eq 24) 'Missing female riders'
    }
    $demo = New-Case 'fresh'
    Run-Initializer $demo
    foreach ($name in @('riders_config.cfg', 'strava_config.cfg')) {
        Assert ((Get-FileHash -LiteralPath "$demo/config/$name").Hash -eq
                (Get-FileHash -LiteralPath "$demo/defaults/$name").Hash) "Wrong fresh config: $name"
    }
    # User edits and empty user files are both preserved on subsequent starts.
    [IO.File]::WriteAllText("$demo/config/riders_config.cfg", 'personal riders')
    [IO.File]::WriteAllText("$demo/config/strava_config.cfg", '')
    Run-Initializer $demo
    Assert ([IO.File]::ReadAllText("$demo/config/riders_config.cfg") -eq 'personal riders') 'Riders overwritten'
    Assert ((Get-Item -LiteralPath "$demo/config/strava_config.cfg").Length -eq 0) 'Empty config overwritten'

    $demo = New-Case 'legacy'
    [IO.File]::WriteAllText("$demo/riders_config.cfg", 'legacy riders')
    [IO.File]::WriteAllText("$demo/strava_config.cfg", 'legacy credentials')
    Run-Initializer $demo
    Assert (-not (Test-Path -LiteralPath "$demo/config")) 'Legacy config masked'
    Assert ([IO.File]::ReadAllText("$demo/riders_config.cfg") -eq 'legacy riders') 'Legacy riders changed'
    Assert ([IO.File]::ReadAllText("$demo/strava_config.cfg") -eq 'legacy credentials') 'Legacy Strava changed'

    $demo = New-Case 'user-data'
    $userConfig = Join-Path $env:APPDATA 'Godot/app_userdata/Velodrome 250 - Sprint Beta/config'
    New-Item -ItemType Directory -Path $userConfig -Force | Out-Null
    foreach ($name in @('riders_config.cfg', 'strava_config.cfg', 'strava_tokens.cfg')) {
        [IO.File]::WriteAllText("$userConfig/$name", "personal $name")
    }
    Run-Initializer $demo
    Assert (-not (Test-Path -LiteralPath "$demo/config")) 'User data config masked'
    foreach ($name in @('riders_config.cfg', 'strava_config.cfg', 'strava_tokens.cfg')) {
        Assert ([IO.File]::ReadAllText("$userConfig/$name") -eq "personal $name") "User data changed: $name"
    }

    $demo = New-Case 'mixed'
    [IO.File]::WriteAllText("$demo/riders_config.cfg", 'legacy riders')
    Run-Initializer $demo
    Assert (-not (Test-Path -LiteralPath "$demo/config/riders_config.cfg")) 'Legacy riders masked'
    Assert (Test-Path -LiteralPath "$demo/config/strava_config.cfg") 'Missing Strava not initialized'
    Write-Host 'PASS: fresh install, repeated start, empty config, legacy config, user data/tokens, mixed config, paths with spaces/brackets'
} finally {
    $env:APPDATA = $originalAppData
    # This unique temporary test directory is owned entirely by this test.
    $resolved = [IO.Path]::GetFullPath($testRoot)
    $temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    if ($resolved.StartsWith($temp, [StringComparison]::OrdinalIgnoreCase) -and
        (Split-Path $resolved -Leaf) -like 'velodrome-demo-config-*') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
